import Foundation

enum WCAccountType: Sendable {
	case user, group
}

let WCAccountUser = WCAccountType.user, WCAccountGroup = WCAccountType.group

/// A line of the files users or groups.
final class WCAccount {
	private static let fieldCount = 26

	private var fields: [String]
	fileprivate var savedFields: [String]?
	private var kind: WCAccountType

	init(record: String, type: WCAccountType) {
		kind = type
		fields = Self.fields(of: record, type: type)
	}

	init!(name: String, type: WCAccountType) {
		kind = type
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

	func record() -> String! { record(of: fields) }

	func record(byApplyingChangesTo record: String) -> String {
		var new = Self.fields(of: record, type: kind)

		for (index, saved) in (savedFields ?? []).enumerated() where fields[index] != saved {
			// The line can have become shorter meanwhile, which only matters beyond the known fields.
			while new.count <= index {
				new.append("0")
			}

			new[index] = fields[index]
		}

		return self.record(of: new)
	}

	func compareName(_ other: WCAccount) -> ComparisonResult {
		fields[0].compare(other.fields[0], options: [.caseInsensitive, .numeric])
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

	func setPassword(_ password: String) {
		setString(password.isEmpty ? "" : PasswordHash.string(of: password), at: 1)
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
	private var deletedNames: Set<String> = []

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
			deletedNames.insert(name)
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
		!deletedNames.isEmpty || all.contains { $0.isChanged() }
	}

	override func lines(byApplyingChangesTo lines: [String]) throws -> [String] {
		// The last one counts if the file has the same name twice.
		var changes = Dictionary(all.filter { $0.isSaved && $0.isChanged() }.map { ($0.savedName!, $0) }) { $1 }
		var result: [String] = []

		for line in lines {
			let name = Self.name(of: line)

			if let name, deletedNames.contains(name) { continue }

			result.append(name.flatMap { changes.removeValue(forKey: $0) }?.record(byApplyingChangesTo: line) ?? line)
		}

		// What another program has deleted but was changed here is still wanted.
		result += changes.sorted { $0.key < $1.key }.map { $0.value.record() }
		result += all.filter { !$0.isSaved }.map { $0.record() }

		if let name = duplicateName(in: result) {
			throw serverError(String(localized: "The name \"\(name)\" is already in use"), type == .group
				? String(localized: "Another program has added a group with this name. Nothing was saved. Choose another name for yours and save again.")
				: String(localized: "Another program has added a user with this name. Nothing was saved. Choose another name for yours and save again."))
		}

		return result
	}

	/// The server only uses the first of two accounts with the same name, so none may be added next to one that another
	/// program has written. Duplicates that were in the file before are none of our business.
	private func duplicateName(in lines: [String]) -> String? {
		let counts = Dictionary(lines.compactMap(Self.name).map { ($0, 1) }, uniquingKeysWith: +)

		return all.first { $0.name() != $0.savedName && counts[$0.name(), default: 0] > 1 }?.name()
	}

	override func didSave() {
		deletedNames = []
		all.forEach { $0.isSaved = true }
	}
}
