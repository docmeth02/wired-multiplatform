import Foundation

// What the model of the Mac app takes from WiredFoundation.

/// The parts of an address such as "wiredtracker://tracker.example.com:2002/Chat".
final class WIURL {
	private let address: String
	private let place: String?

	private init(address: String, place: String?) {
		self.address = address
		self.place = place
	}

	static func url(with string: String) -> Any? {
		let parts = string.trimmingCharacters(in: .whitespaces).components(separatedBy: "://")
		let rest = parts.count > 1 ? parts.dropFirst(parts.count > 2 ? 2 : 1).joined(separator: "://") : parts[0]
		let slash = rest.firstIndex(of: "/")
		let address = rest[..<(slash ?? rest.endIndex)]

		// Without a scheme it is only an address if the name says so.
		guard parts.count > 1 || address.hasPrefix("www.") || address.hasPrefix("wired.") else { return nil }

		let host = address.firstIndex(of: "@").map { address[address.index(after: $0)...] } ?? address

		return WIURL(address: String(host), place: slash.map { String(rest[$0...].prefix { $0 != "?" }) })
	}

	func hostpair() -> String? { address }
	func path() -> String? { place }
}

let WIDateFormatterNormalNaturalLanguageStyle = 1

/// Writes "today 12:00" for a date of today.
final class WIDateFormatter {
	var timeStyle = DateFormatter.Style.none
	var dateStyle = DateFormatter.Style.none

	func setNaturalLanguageStyle(_ style: Int) {}

	func string(from date: Date) -> String {
		let calendar = Calendar.current
		let day = calendar.isDateInToday(date) ? String(localized: "today") : calendar.isDateInYesterday(date) ? String(localized: "yesterday") : nil
		let formatter = DateFormatter()

		formatter.timeStyle = timeStyle
		formatter.dateStyle = day == nil ? dateStyle : .none

		return [day, formatter.string(from: date)].compactMap { $0 }.joined(separator: " ")
	}
}

extension NSString {
	/// Foundation has it only for Apple's systems. On Windows it is the path as its programs show it.
	var abbreviatingWithTildeInPath: String {
		#if os(Windows)
		return replacingOccurrences(of: "/", with: "\\")
		#else
		let path = self as String, home = FileManager.default.homeDirectoryForCurrentUser.path

		return path == home || path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
		#endif
	}

	static func humanReadableStringForSize(inBytes bytes: UInt64) -> String {
		if bytes < 1000 { return String(localized: "\(bytes) bytes") }

		var size = Double(bytes) / 1024, unit = 0
		let units = ["KB", "MB", "GB", "TB", "PB"]

		while size >= 1000, unit < units.count - 1 {
			size /= 1024
			unit += 1
		}

		return size.formatted(.number.precision(.fractionLength(0...1))) + " " + units[unit]
	}
}

extension Progress {
	/// Foundation has the one without arguments only for Apple's systems, and an extension can only have it like this.
	convenience init(parent: Void = ()) {
		self.init(parent: nil, userInfo: nil)
	}
}

func autoreleasepool<Result>(_ body: () throws -> Result) rethrows -> Result { try body() }
