import CServer
import Foundation
import ucrt

/// Starts the server when the user logs in, with a command in the registry.
enum LoginItem {
	static let name = "Wired Classic Server"
	static let key = #"Software\Microsoft\Windows\CurrentVersion\Run"#

	/// Tests must not change what this computer does.
	static var path: String { WCDataPath() + "/autostart.txt" }

	/// Backslashes only have a meaning before a quote.
	static func quoted(_ argument: String) -> String {
		"\"" + argument.replacing(/(\\*)"/) { "\($0.1)\($0.1)\\\"" }.replacing(/\\+$/) { "\($0.0)\($0.0)" } + "\""
	}

	private static var command: String {
		([ServerProcess.agent.path, WCDataPath(), ServerProcess.executable.path] + WCSettings.shared().launchArguments())
			.map(quoted).joined(separator: " ")
	}

	static func registered(in key: String = key) -> String? {
		let text = wired_registry_text(key, name)

		defer { free(text) }

		return text.map { String(cString: $0) }
	}

	static func register(_ command: String?, in key: String = key) throws {
		let error = wired_registry_set(key, name, command)

		if error != 0 {
			let text = wired_error_text(UInt32(bitPattern: error))

			defer { free(text) }

			throw serverError(String(localized: "The server cannot be started at login"), text.map { String(cString: $0) } ?? "\(error)")
		}
	}

	private static var current: String? {
		WCSettings.hasCustomDataPath() ? (try? StoredFile.read(path)).map { String(decoding: $0, as: UTF8.self) } : registered()
	}

	static var isOn: Bool { current != nil }

	static var isOutdated: Bool { current.map { $0 != command } ?? false }

	static func set(_ value: Bool) throws {
		if !WCSettings.hasCustomDataPath() {
			try register(value ? command : nil)
		} else if value {
			try StoredFile.replace(path, with: Data(command.utf8))
		} else if isOn {
			StoredFile.remove(path)
		}
	}
}
