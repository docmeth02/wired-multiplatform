import CServer
import Foundation
import ucrt

/// Starts the server when the user logs in, with a command in the registry.
enum LoginItem {
	static let name = "Wired Classic Server"
	static let key = #"Software\Microsoft\Windows\CurrentVersion\Run"#

	/// Of a command, as Windows documents it.
	static let limit = 260

	/// What the helper starts the server with, as that would be too long for the command.
	static var argumentsPath: String { WCDataPath() + "/autostart" }
	/// Tests must not change what this computer does.
	static var path: String { WCDataPath() + "/autostart.txt" }

	/// Backslashes only have a meaning before a quote.
	static func quoted(_ argument: String) -> String {
		"\"" + argument.replacing(/(\\*)"/) { "\($0.1)\($0.1)\\\"" }.replacing(/\\+$/) { "\($0.0)\($0.0)" } + "\""
	}

	/// Windows ignores a program whose path has slashes instead of backslashes, without a word.
	private static var command: String {
		[ServerProcess.agent.path, WCDataPath()].map { quoted($0.replacing("/", with: "\\")) }.joined(separator: " ")
	}

	private static var arguments: [String] { [ServerProcess.executable.path] + WCSettings.shared().launchArguments() }
	private static var argumentsFile: Data { Data(arguments.map { $0 + "\n" }.joined().utf8) }

	private static func fail(_ error: Int32) -> Error {
		let text = wired_error_text(UInt32(bitPattern: error))

		defer { free(text) }

		return serverError(String(localized: "The server cannot be started at login"), text.map { String(cString: $0) } ?? "\(error)")
	}

	static func registered(in key: String = key) -> String? {
		let text = wired_registry_text(key, name)

		defer { free(text) }

		return text.map { String(cString: $0) }
	}

	static func register(_ command: String?, in key: String = key) throws {
		let error = wired_registry_set(key, name, command)

		if error != 0 { throw fail(Int32(error)) }
	}

	private static var current: String? {
		WCSettings.hasCustomDataPath() ? (try? StoredFile.read(path)).map { String(decoding: $0, as: UTF8.self) } : registered()
	}

	static var isOn: Bool { current != nil }

	static var isOutdated: Bool { current.map { $0 != command || (try? StoredFile.read(argumentsPath)) != argumentsFile } ?? false }

	static func set(_ value: Bool) throws {
		if value {
			guard command.utf16.count <= limit else { throw fail(ERROR_FILENAME_EXCED_RANGE) }

			// Such a character would end the line in the file.
			if let argument = arguments.first(where: { $0.unicodeScalars.contains { $0.properties.generalCategory == .control } }) {
				throw serverError(String(localized: "The server cannot be started at login"), argument)
			}

			try StoredFile.replace(argumentsPath, with: argumentsFile)
		}

		if !WCSettings.hasCustomDataPath() {
			try register(value ? command : nil)
		} else if value {
			try StoredFile.replace(path, with: Data(command.utf8))
		} else if isOn {
			StoredFile.remove(path)
		}

		if !value { StoredFile.remove(argumentsPath) }
	}
}
