import Foundation

/// Set to use another data folder, for tests.
let WCDataPathEnvironmentKey = "WIRED_SERVER_ROOT"

/// The same path always has the same form, also on Windows: with "/" between the names.
func WCDataPath() -> String {
	if let path = ProcessInfo.processInfo.environment[WCDataPathEnvironmentKey], !path.isEmpty {
		return StoredFile.long(URL(filePath: path).standardizedFileURL.path)
	}

	return StoredFile.dataFolder.path
}

func WCExpandWiredPath(_ path: String) -> String! {
	let path = StoredFile.expanded(path)

	return StoredFile.isAbsolute(path) ? path : WCDataPath() + "/" + path
}

/// What the server is started with, in settings.plist.
final class WCSettings {
	private struct Values: Codable {
		var LogFile: String?
		var LogFileLines: Int32?
	}

	private static let file = "settings.plist"
	nonisolated(unsafe) private static let settings = WCSettings()

	private let lock = NSLock()
	private var values = Values()

	static func hasCustomDataPath() -> Bool {
		ProcessInfo.processInfo.environment[WCDataPathEnvironmentKey]?.isEmpty == false
	}

	static func shared() -> WCSettings! { settings }

	private init() {
		reload()
	}

	/// Reads the file again, for another data folder in the same process.
	func reload() {
		let new = (try? StoredFile.read(WCExpandWiredPath(Self.file))).flatMap { try? PropertyListDecoder().decode(Values.self, from: $0) }

		lock.withLock { values = new ?? Values() }
	}

	func logFile() -> String! {
		let path = lock.withLock { values.LogFile } ?? ""

		return WCExpandWiredPath(path.isEmpty ? "wired.log" : path)
	}

	func logFileLines() -> Int32 {
		lock.withLock { values.LogFileLines } ?? 0
	}

	func launchArguments() -> [String] {
		let lines = logFileLines()

		return ["-D", "-d", WCDataPath(), "-f", WCExpandWiredPath("etc/wired.conf"), "-L", logFile()] + (lines > 0 ? ["-i", String(lines)] : [])
	}

	/// The values only change if they could be saved, so that saving can be tried again.
	func setLogFile(_ path: String, lines: Int32) throws {
		let new = Values(LogFile: path, LogFileLines: lines)
		let encoder = PropertyListEncoder()

		encoder.outputFormat = .xml
		try StoredFile.replace(WCExpandWiredPath(Self.file), with: encoder.encode(new))
		lock.withLock { values = new }
	}
}
