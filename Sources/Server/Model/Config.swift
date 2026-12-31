import Foundation

/// The settings in wired.conf, of which only the lines that were changed are written.
final class WCConfig: WCTextFile {
	/// What the server uses for a setting that is not in the file, see wd_wi_settings_spec in wired/wired/settings.c.
	private static let defaultValues = [
		"name": "Wired Server",
		"description": "Wired Server",
		"port": "2000",
		"total downloads": "10",
		"total uploads": "10",
		"client downloads": "1",
		"client uploads": "1",
		"files": "files",
		"pid": "wired.pid",
		"status": "wired.status",
		"users": "users",
		"groups": "groups",
		"news": "news",
		"banlist": "banlist",
		"certificate": "etc/certificate.pem",
		"database": "database",
		"picture folder": "pictures",
		"new accounts": "invite",
		"connects time": "720",
		"events time": "720",
		"history time": "604800",
		"history size": "50000000",
		"pictures": "yes",
		"picture space": "1000000000",
		"attachments": "yes",
		"attachments folder": "Attachments",
	]

	private var values: [String: [String]] = [:]
	private var changedKeys: Set<String> = []

	override init(contentsOfFile path: String) throws {
		try super.init(contentsOfFile: path)
		readValues()
	}

	/// Reads a line as wi_settings_read_file() in libwired does: a restore relies on it that the server uses nothing else. `nil` for a
	/// line that is no setting. A character that is combined with another one must not hide it, so this looks at each by itself.
	private static func parts(of line: String) -> (key: String, value: String)? {
		let scalars = line.unicodeScalars

		guard let equals = scalars.firstIndex(of: "=") else { return nil }

		let key = trimmed(scalars[..<equals])

		if key.unicodeScalars.first == "#" { return nil }

		var value = scalars[scalars.index(after: equals)...]

		// The server only takes one away, and on Windows WCTextFile has done so.
		#if !os(Windows)
		if value.last == "\r" { value.removeLast() }
		#endif

		// Some other characters would become letters.
		return (key.unicodeScalars.allSatisfy(\.isASCII) ? key.lowercased() : key, trimmed(value))
	}

	/// Without what the server takes for white space.
	private static func trimmed(_ text: Substring.UnicodeScalarView) -> String {
		func isSpace(_ scalar: Unicode.Scalar) -> Bool { scalar == " " || scalar == "\t" || scalar == "\n" }

		let start = text.drop(while: isSpace)

		return String(String.UnicodeScalarView(start.reversed().drop(while: isSpace).reversed()))
	}

	static func key(ofLine line: String) -> String! { parts(of: line)?.key }
	static func value(ofLine line: String) -> String! { parts(of: line)?.value }

	/// Those in the file.
	func keys() -> [Any]! { Array(values.keys) }

	private func readValues() {
		values = [:]
		changedKeys = []

		for case let (key, value)? in lines().map(Self.parts) {
			values[key, default: []].append(value)
		}
	}

	/// The server uses the last one if a setting appears more than once.
	func string(forKey key: String) -> String! {
		values[key]?.last ?? Self.defaultValues[key] ?? ""
	}

	func array(forKey key: String) -> [Any]! {
		values[key] ?? []
	}

	func path(forKey key: String) -> String! {
		WCExpandWiredPath(string(forKey: key))
	}

	func bool(forKey key: String) -> Bool {
		let string = string(forKey: key).lowercased()

		return ["yes", "true"].contains(string) || (string as NSString).intValue > 0
	}

	func int(forKey key: String) -> Int32 {
		(string(forKey: key) as NSString).intValue
	}

	func setString(_ string: String, forKey key: String) {
		setArray(string.isEmpty ? [] : [string], forKey: key)
	}

	func setArray(_ array: [String], forKey key: String) {
		let new = array.map { $0.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces) }

		guard new != values[key] ?? [] else { return }

		changedKeys.insert(key)
		values[key] = new.isEmpty ? nil : new
	}

	override func isChanged() -> Bool { !changedKeys.isEmpty }

	override func lines(byApplyingChangesTo lines: [String]) throws -> [String] {
		var result = lines

		for key in changedKeys.sorted() {
			let old = result.indices.filter { Self.parts(of: result[$0])?.key == key }
			// A new setting is placed below its commented out example.
			let place = old.first ?? result.firstIndex { $0.hasPrefix("#\(key) =") }.map { $0 + 1 } ?? result.count

			for index in old.reversed() {
				result.remove(at: index)
			}

			result.insert(contentsOf: (values[key] ?? []).map { "\(key) = \($0)" }, at: place)
		}

		return result
	}

	override func didSave() {
		readValues()
	}
}
