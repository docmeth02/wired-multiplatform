import CRights
import Foundation

enum WCAccountType: Sendable {
	case user, group
}

let WCAccountUser = WCAccountType.user, WCAccountGroup = WCAccountType.group

/// What an account may do beyond its privileges. The values are those of the server.
enum WCRightSetting: Int32, Sendable {
	case derived = -1, denied, given
}

let WCRightDerived = WCRightSetting.derived, WCRightDenied = WCRightSetting.denied, WCRightGiven = WCRightSetting.given

/// A line of the files users or groups.
final class WCAccount {
	private static let fieldCount = 26
	/// What comes after the folder has a name, see wired/wired/identities.c.
	private static let namedFieldsStart = 27
	private static let identityKey = "id=", rightsKey = "rights="

	private var fields: [String]
	fileprivate var savedFields: [String]?
	private var kind: WCAccountType
	private let identityKind: WCAccountType

	init(record: String, type: WCAccountType) {
		(kind, identityKind) = (type, type)
		fields = Self.fields(of: record, type: type)
	}

	init!(name: String, type: WCAccountType) {
		(kind, identityKind) = (type, type)
		fields = Self.fields(of: "", type: type)
		setName(name)
		setGetUserInfo(true)
		setPostNews(true)
		setDownload(true)
		setUpload(true)
	}

	private static func fields(of record: String, type: WCAccountType) -> [String] {
		var fields = record.components(separatedBy: ":")

		// Groups have no password and group.
		if type == .group {
			fields.insert(contentsOf: ["", ""], at: 1)
		}

		// Old records can be shorter; additional fields are kept.
		while fields.count < fieldCount {
			fields.append(fields.count < 3 ? "" : "0")
		}

		return fields
	}

	private func record(of fields: [String]) -> String {
		var fields = fields

		if kind == .group {
			fields.removeSubrange(1...2)
		}

		return fields.joined(separator: ":")
	}

	var isSaved: Bool {
		get { savedFields != nil }
		set { savedFields = newValue ? fields : nil }
	}

	var savedName: String? { savedFields?[0] }

	func isChanged() -> Bool { fields != savedFields }

	/// A user that becomes a group, or the reverse, is another account, for which the server chooses the identity.
	func record() -> String! {
		record(of: kind == identityKind ? fields : fieldsWithoutIdentity)
	}

	private var fieldsWithoutIdentity: [String] {
		fields.enumerated().filter { $0.offset < Self.namedFieldsStart || !$0.element.hasPrefix(Self.identityKey) }.map(\.element)
	}

	/// For one that takes the place of another. What the server knows about the identity belongs to it then.
	func record(withIdentityOf account: WCAccount) -> String! {
		var fields = fieldsWithoutIdentity

		if let index = Self.index(of: Self.identityKey, in: account.fields) {
			fields += Array(repeating: "", count: max(Self.namedFieldsStart - fields.count, 0))
			fields.insert(account.fields[index], at: Self.namedFieldsStart)
		}

		return record(of: fields)
	}

	func record(byApplyingChangesTo record: String) -> String {
		var new = Self.fields(of: record, type: kind)

		for index in 0..<Self.fieldCount where savedFields.map({ $0[index] != fields[index] }) == true {
			new[index] = fields[index]
		}

		for right in Self.rightNames {
			let setting = setting(ofRight: right)

			if setting != Self.setting(of: right, in: savedFields ?? []) {
				Self.set(setting, of: right, in: &new)
			}
		}

		return self.record(of: new)
	}

	func compareName(_ other: WCAccount) -> ComparisonResult {
		fields[0].compare(other.fields[0], options: [.caseInsensitive, .numeric])
	}

	// MARK: - Named fields

	private static func index(of key: String, in fields: [String]) -> Int? {
		fields.indices.dropFirst(namedFieldsStart).first { fields[$0].hasPrefix(key) }
	}

	/// The server gives one to each account. It tells apart those that had the same name one after another.
	var savedIdentity: String? {
		savedFields.flatMap { fields in Self.index(of: Self.identityKey, in: fields).map { fields[$0] } }
	}

	/// The server completes a short record then.
	fileprivate static func hasOnlyGotIdentity(_ line: String, _ newLine: String, type: WCAccountType) -> Bool {
		let index = type == .group ? namedFieldsStart - 2 : namedFieldsStart
		let new = newLine.components(separatedBy: ":")
		var fields = line.components(separatedBy: ":")

		guard new.count > index, new[index].hasPrefix(identityKey) else { return false }

		fields += Array(repeating: "", count: max(index - fields.count, 0))
		fields.insert(new[index], at: index)

		return fields == new
	}

	/// All that the server knows, by their names in the file.
	private nonisolated(unsafe) static let rules = withUnsafeBytes(of: wd_right_rules) { Array($0.bindMemory(to: wd_right_rule_t.self)) }
	private static let rightNames = rules.map { String(cString: $0.name) }

	static func rights() -> [Any]? { rightNames }

	/// Those that are set, as "name=1" and "name=0" with spaces between.
	private static func rights(in fields: [String]) -> String {
		index(of: rightsKey, in: fields).map { String(fields[$0].dropFirst(rightsKey.count)) } ?? ""
	}

	private static func setting(of right: String, in fields: [String]) -> WCRightSetting {
		WCRightSetting(rawValue: Int32(wd_right_setting(rights(in: fields), right).rawValue)) ?? .derived
	}

	/// The field stays without a right, so that those behind it keep their place.
	private static func set(_ setting: WCRightSetting, of right: String, in fields: inout [String]) {
		guard setting != Self.setting(of: right, in: fields),
			let rights = wd_right_settings_by_setting(rights(in: fields), right, wd_right_setting_t(numericCast(setting.rawValue))) else { return }

		defer { free(rights) }

		let field = rightsKey + String(cString: rights)

		if let index = index(of: rightsKey, in: fields) {
			fields[index] = field
		} else {
			fields += Array(repeating: "", count: max(namedFieldsStart - fields.count, 0)) + [field]
		}
	}

	func setting(ofRight right: String) -> WCRightSetting { Self.setting(of: right, in: fields) }
	func setSetting(_ setting: WCRightSetting, ofRight right: String) { Self.set(setting, of: right, in: &fields) }

	/// The server tells members and guests apart like this.
	static func isMember(withName name: String, hasPassword: Bool) -> Bool {
		hasPassword && name != "guest"
	}

	/// Whether the account has it as long as it is not set.
	func derivesRight(_ right: String, isMember: Bool) -> Bool {
		var privileges = wd_right_privileges_t(clear_news: clearNews(), create_accounts: createAccounts(), edit_accounts: editAccounts(),
			elevate_privileges: elevatePrivileges(), kick_users: kickUsers(), ban_users: banUsers())

		return Self.rightNames.firstIndex(of: right).map { index in withUnsafePointer(to: Self.rules[index]) { wd_right_is_derived($0, &privileges, isMember) } } ?? false
	}

	// MARK: - Fields

	/// Without the characters that separate fields and records.
	private func setString(_ string: String, at index: Int) {
		fields[index] = string.components(separatedBy: CharacterSet.newlines.union(CharacterSet(charactersIn: ":"))).joined()
	}

	private func bool(at index: Int) -> Bool {
		fields[index].lowercased() == "yes" || int(at: index) > 0
	}

	private func setBool(_ value: Bool, at index: Int) {
		if value != bool(at: index) {
			fields[index] = value ? "1" : "0"
		}
	}

	private func int(at index: Int) -> Int32 {
		(fields[index] as NSString).intValue
	}

	private func setInt(_ value: Int32, at index: Int) {
		if value != int(at: index) {
			fields[index] = String(value)
		}
	}

	func type() -> WCAccountType { kind }
	func setType(_ type: WCAccountType) { kind = type }

	func name() -> String! { fields[0] }

	func setName(_ name: String) {
		// It would turn the record into a comment.
		setString(String(name.drop { $0 == "#" }), at: 0)
	}

	func password() -> String! { fields[1] }

	func setPassword(_ password: String?) {
		setString(password.map { $0.isEmpty ? "" : PasswordHash.string(of: $0) } ?? "", at: 1)
	}

	func hasPassword() -> Bool {
		!fields[1].isEmpty && fields[1].lowercased() != PasswordHash.token(of: "")
	}

	func group() -> String! { fields[2] }
	func setGroup(_ group: String) { setString(group, at: 2) }

	func getUserInfo() -> Bool { bool(at: 3) }
	func setGetUserInfo(_ value: Bool) { setBool(value, at: 3) }
	func broadcast() -> Bool { bool(at: 4) }
	func setBroadcast(_ value: Bool) { setBool(value, at: 4) }
	func postNews() -> Bool { bool(at: 5) }
	func setPostNews(_ value: Bool) { setBool(value, at: 5) }
	func clearNews() -> Bool { bool(at: 6) }
	func setClearNews(_ value: Bool) { setBool(value, at: 6) }
	func download() -> Bool { bool(at: 7) }
	func setDownload(_ value: Bool) { setBool(value, at: 7) }
	func upload() -> Bool { bool(at: 8) }
	func setUpload(_ value: Bool) { setBool(value, at: 8) }
	func uploadAnywhere() -> Bool { bool(at: 9) }
	func setUploadAnywhere(_ value: Bool) { setBool(value, at: 9) }
	func createFolders() -> Bool { bool(at: 10) }
	func setCreateFolders(_ value: Bool) { setBool(value, at: 10) }
	func moveFiles() -> Bool { bool(at: 11) }
	func setMoveFiles(_ value: Bool) { setBool(value, at: 11) }
	func deleteFiles() -> Bool { bool(at: 12) }
	func setDeleteFiles(_ value: Bool) { setBool(value, at: 12) }
	func viewDropBoxes() -> Bool { bool(at: 13) }
	func setViewDropBoxes(_ value: Bool) { setBool(value, at: 13) }
	func createAccounts() -> Bool { bool(at: 14) }
	func setCreateAccounts(_ value: Bool) { setBool(value, at: 14) }
	func editAccounts() -> Bool { bool(at: 15) }
	func setEditAccounts(_ value: Bool) { setBool(value, at: 15) }
	func deleteAccounts() -> Bool { bool(at: 16) }
	func setDeleteAccounts(_ value: Bool) { setBool(value, at: 16) }
	func elevatePrivileges() -> Bool { bool(at: 17) }
	func setElevatePrivileges(_ value: Bool) { setBool(value, at: 17) }
	func kickUsers() -> Bool { bool(at: 18) }
	func setKickUsers(_ value: Bool) { setBool(value, at: 18) }
	func banUsers() -> Bool { bool(at: 19) }
	func setBanUsers(_ value: Bool) { setBool(value, at: 19) }
	func cannotBeKicked() -> Bool { bool(at: 20) }
	func setCannotBeKicked(_ value: Bool) { setBool(value, at: 20) }
	func downloadSpeed() -> Int32 { int(at: 21) }
	func setDownloadSpeed(_ value: Int32) { setInt(value, at: 21) }
	func uploadSpeed() -> Int32 { int(at: 22) }
	func setUploadSpeed(_ value: Int32) { setInt(value, at: 22) }
	func setTopic() -> Bool { bool(at: 25) }
	func setSetTopic(_ value: Bool) { setBool(value, at: 25) }

	/// The server uses the same rule to refuse such accounts without a password.
	var canAdministerServer: Bool {
		createAccounts() || editAccounts() || deleteAccounts() || elevatePrivileges() || kickUsers() || banUsers()
	}
}

/// The file users or groups.
final class WCAccounts: WCTextFile {
	private let type: WCAccountType
	private var all: [WCAccount] = []
	private var deletedAccounts: [(name: String, identity: String?)] = []

	init(contentsOfFile path: String, type: WCAccountType) throws {
		self.type = type
		try super.init(contentsOfFile: path)

		all = lines().filter { Self.name(of: $0) != nil }.map { line in
			let account = WCAccount(record: line, type: type)

			account.isSaved = true

			return account
		}
	}

	private static func name(of line: String) -> String? {
		line.isEmpty || line.hasPrefix("#") ? nil : line.components(separatedBy: ":")[0]
	}

	func accounts() -> [Any]! { all }

	func addAccount(_ account: WCAccount) {
		all.append(account)
	}

	func deleteAccount(_ account: WCAccount) {
		guard let index = all.firstIndex(where: { $0 === account }) else { return }

		if let name = account.savedName {
			deletedAccounts.append((name, account.savedIdentity))
		}

		account.isSaved = false
		all.remove(at: index)
	}

	func account(withName name: String) -> WCAccount? {
		all.first { $0.name() == name }
	}

	func administratorWithoutPassword(inGroups groups: WCAccounts) -> WCAccount? {
		all.first { account in
			let group = account.group().isEmpty ? nil : groups.account(withName: account.group())

			return !account.hasPassword() && (group ?? account).canAdministerServer
		}
	}

	/// Two accounts with one name could not be told apart in the file.
	func renameAccount(_ account: WCAccount, toName name: String) -> Bool {
		let oldName: String = account.name()

		account.setName(name)

		if !account.name().isEmpty, !all.contains(where: { $0 !== account && $0.name() == account.name() }) { return true }

		account.setName(oldName)

		return false
	}

	func replaceGroup(_ group: String, withGroup newGroup: String) {
		for account in all where account.group() == group {
			account.setGroup(newGroup)
		}
	}

	override func isChanged() -> Bool {
		!deletedAccounts.isEmpty || all.contains { $0.isChanged() }
	}

	override func lines(byApplyingChangesTo lines: [String]) throws -> [String] {
		var deletedLines: Set<Int> = []
		var changes: [Int: WCAccount] = [:]
		var newRecords: [String] = []

		for (name, identity) in deletedAccounts {
			if let index = try index(of: name, identity: identity, in: lines) {
				deletedLines.insert(index)
			}

			// Without an identity, others with the name can't be told apart, and would take its place.
			if identity == nil {
				deletedLines.formUnion(lines.indices.filter { Self.name(of: lines[$0]) == name })
			}
		}

		for account in all where !account.isSaved || account.isChanged() {
			// What another program has deleted but was changed here is still wanted.
			if let name = account.savedName, let index = try index(of: name, identity: account.savedIdentity, in: lines) {
				changes[index] = account
			} else {
				newRecords.append(account.record())
			}
		}

		let result = lines.indices.filter { !deletedLines.contains($0) }.map { index in
			changes[index]?.record(byApplyingChangesTo: lines[index]) ?? lines[index]
		} + newRecords

		if let name = duplicateName(in: result) {
			throw serverError(String(localized: "The name \"\(name)\" is already in use"), type == .group
				? String(localized: "Another program has added a group with this name. Nothing was saved. Choose another name for yours and save again.")
				: String(localized: "Another program has added a user with this name. Nothing was saved. Choose another name for yours and save again."))
		}

		return result
	}

	/// An account that another program has renamed is still the same. If only others have its name now, the changes were not
	/// meant for them. Without an identity, as in the files of older servers, only the name counts.
	private func index(of name: String, identity: String?, in lines: [String]) throws -> Int? {
		var renamedIndex: Int?
		var isReplaced = false

		for (index, line) in lines.enumerated() where Self.name(of: line) != nil {
			let account = WCAccount(record: line, type: type)

			account.isSaved = true

			let isSame = identity == nil || account.savedIdentity == identity

			if account.name() == name {
				if isSame { return index }

				isReplaced = true
			} else if identity != nil, isSame, renamedIndex == nil {
				renamedIndex = index
			}
		}

		if isReplaced {
			throw serverError(String(localized: "The name \"\(name)\" belongs to another account now"),
				String(localized: "Another program has replaced the account since it was read. Nothing was saved. To see the current accounts, save again and discard your changes."))
		}

		return renamedIndex
	}

	/// The server gives an identity to each new account, which is nothing that the user has to decide about.
	override func isChangedByOthers() -> Bool {
		guard isChangedOnDisk() else { return false }

		guard let current = try? WCAccounts(contentsOfFile: path(), type: type) else { return true }

		let old = lines(), new = current.lines()

		return old.count != new.count || zip(old, new).contains { $0 != $1 && !WCAccount.hasOnlyGotIdentity($0, $1, type: type) }
	}

	/// The server only uses the first of two accounts with the same name, so none may be added next to one that another
	/// program has written. Duplicates that were in the file before are none of our business.
	private func duplicateName(in lines: [String]) -> String? {
		let counts = Dictionary(lines.compactMap(Self.name).map { ($0, 1) }, uniquingKeysWith: +)

		return all.first { $0.name() != $0.savedName && counts[$0.name(), default: 0] > 1 }?.name()
	}

	override func didSave() {
		deletedAccounts = []
		all.forEach { $0.isSaved = true }
	}
}
