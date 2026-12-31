import Foundation

/// There was no server on these systems before, so there is nothing to import.
let WCOldInstallationPath = ""

/// Creates the data folder of the server. The configuration file is written last: without it nothing is installed.
enum WCInstaller {
	private static let privateNames = ["banlist", "groups", "news", "users"]

	static func isInstalled() -> Bool {
		FileManager.default.fileExists(atPath: WCExpandWiredPath("etc/wired.conf"))
	}

	static func hasInstallation(atPath path: String) -> Bool { false }

	static func importInstallation(atPath path: String) throws {
		throw CocoaError(.featureUnsupported)
	}

	/// Everything is prepared beside the folder and then renamed, so that an incomplete one never exists.
	static func installDefaults() throws {
		let manager = FileManager.default
		let folder = WCDataPath(), new = folder + ".new"

		// From an attempt that was interrupted.
		if manager.fileExists(atPath: new) {
			try manager.removeItem(atPath: new)
		}

		try manager.createDirectory(at: URL(filePath: folder).deletingLastPathComponent(), withIntermediateDirectories: true)

		do {
			try fill(new)

			let old = try keepOldFolder(folder)

			do {
				try manager.moveItem(atPath: new, toPath: folder)
			} catch {
				if let old { try? manager.moveItem(atPath: old, toPath: folder) }

				throw error
			}
		} catch {
			try? manager.removeItem(atPath: new)

			throw error
		}
	}

	/// The files of a new server.
	private static let defaults = StoredFile.programFolder.appending(path: "Defaults")

	/// A file of a new server.
	static func path(ofDefault name: String) -> String! { defaults.appending(path: name).path }

	/// The server runs as the user who opened the application.
	static func setUserOf(_ config: WCConfig) {
		for (key, value) in StoredFile.owner where config.string(forKey: key) != value {
			config.setString(value, forKey: key)
		}
	}

	/// The folder without which nobody knows whether this file exists, or `nil`. A drive may not be connected, and can leave an empty
	/// folder where it is mounted.
	static func missingFolder(ofPath path: String, outside folder: String) -> String? {
		let path = Files.resolvedTarget(ofLink: path), parent = Files.resolved((path as NSString).deletingLastPathComponent)

		if !Files.exists(parent) { return parent }

		guard let names = try? Files.names(in: parent), !Files.exists(path), !Files.isInside(parent, folder),
			names.allSatisfy({ $0.hasPrefix(".") }) else { return nil }

		return parent
	}

	static func defaultGroups() throws -> WCAccounts {
		try WCAccounts(contentsOfFile: defaults.appending(path: "groups").path, type: .group)
	}

	private static func fill(_ folder: String) throws {
		try StoredFile.createPrivateFolder(folder)
		try StoredFile.createPrivateFolder(folder + "/etc")
		try copyFolder(defaults.appending(path: "files"), to: folder + "/files")

		for name in privateNames + ["etc/wired.conf"] {
			try StoredFile.replace(folder + "/" + name, with: Data(contentsOf: defaults.appending(path: name)))
		}

		let config = try WCConfig(contentsOfFile: folder + "/etc/wired.conf")

		setUserOf(config)
		try config.save()
	}

	/// With the hidden files that tell the server what kind of folder it is.
	private static func copyFolder(_ source: URL, to path: String) throws {
		let manager = FileManager.default

		try StoredFile.createFolder(path)

		for name in try manager.contentsOfDirectory(atPath: source.path) {
			let url = source.appending(path: name)

			if try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true {
				try copyFolder(url, to: path + "/" + name)
			} else {
				try Data(contentsOf: url).write(to: URL(filePath: path + "/" + name))
			}
		}
	}

	/// Without a configuration it is not a usable data folder, but it may hold something of the user.
	private static func keepOldFolder(_ folder: String) throws -> String? {
		let manager = FileManager.default

		guard manager.fileExists(atPath: folder) else { return nil }

		var old = folder + ".old", number = 2

		while manager.fileExists(atPath: old) {
			old = "\(folder).old \(number)"
			number += 1
		}

		try manager.moveItem(atPath: folder, toPath: old)

		return old
	}
}
