import Foundation

/// Starts the server when the user logs in, with a file that all desktops know.
enum LoginItem {
	private static let identifier = "com.zanka.WiredClassicServer"

	static var path: String {
		let environment = ProcessInfo.processInfo.environment

		if WCSettings.hasCustomDataPath() { return WCDataPath() + "/autostart/\(identifier).desktop" }

		// In a sandbox, the other variable leads to a folder of the application.
		let variables = ["HOST_XDG_CONFIG_HOME"] + (environment["FLATPAK_ID"] == nil ? ["XDG_CONFIG_HOME"] : [])
		let folder = variables.compactMap { environment[$0] }.first { $0.hasPrefix("/") }
			?? FileManager.default.homeDirectoryForCurrentUser.appending(path: ".config").path

		return folder + "/autostart/\(identifier).desktop"
	}

	/// In quotes, with the characters escaped that have a meaning there, and once more for the file itself.
	private static func quoted(_ argument: String) -> String {
		let escaped = argument.map { "\"`$\\".contains($0) ? "\\\($0)" : String($0) }.joined()

		return "\"" + escaped.replacing("\\", with: "\\\\").replacing("%", with: "%%") + "\""
	}

	private static var command: [String] {
		let environment = ProcessInfo.processInfo.environment
		let start = environment["FLATPAK_ID"].map { ["flatpak", "run", "--command=wired-server-agent", $0] } ?? [ServerProcess.agent.path]

		return start + [WCDataPath(), ServerProcess.executable.path] + WCSettings.shared().launchArguments()
	}

	private static var entry: String {
		"""
			[Desktop Entry]
			Type=Application
			Name=Wired Classic Server
			Exec=\(command.map(quoted).joined(separator: " "))
			Icon=\(identifier)
			NoDisplay=true
			X-GNOME-Autostart-enabled=true

			"""
	}

	static var isOn: Bool { FileManager.default.fileExists(atPath: path) }

	static var isOutdated: Bool {
		isOn && (try? StoredFile.read(path)) != Data(entry.utf8)
	}

	static func set(_ value: Bool) throws {
		if value {
			// Such a character would end the line in the file, and what follows would be a setting of its own.
			if let argument = command.first(where: { $0.unicodeScalars.contains { $0.properties.generalCategory == .control } }) {
				throw serverError(String(localized: "The server cannot be started at login"), argument)
			}

			try FileManager.default.createDirectory(at: URL(filePath: path).deletingLastPathComponent(), withIntermediateDirectories: true)
			try StoredFile.replace(path, with: Data(entry.utf8))
		} else if isOn {
			try FileManager.default.removeItem(atPath: path)
		}
	}
}
