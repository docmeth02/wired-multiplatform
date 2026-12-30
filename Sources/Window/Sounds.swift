import Foundation
import SwiftUI

/// The sounds of the system, and those that the user has put into a folder. The settings keep their names.
@MainActor
enum Sounds {
	struct Sound: Identifiable {
		/// The name of the file, with its ending only if another one would be called the same.
		let id: String
		let title: String
		let file: URL
	}

	/// What the user puts there appears in the settings.
	static let ownFolder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
		.appendingPathComponent("Wired Classic", isDirectory: true).appendingPathComponent("Sounds", isDirectory: true)

	#if os(Windows)
	/// Windows plays nothing else here.
	private static let endings: Set = ["wav"]
	/// They are too long for an event, or belong to the recognition of speech.
	private static let unsuitable = ["Alarm", "Ring0", "Ring1", "Speech "]
	private static let systemFolder: URL? = ProcessInfo.processInfo.environment["SystemRoot"]
		.map { URL(fileURLWithPath: $0, isDirectory: true).appendingPathComponent("Media", isDirectory: true) }

	/// What was played for the names of macOS, which the settings had until 2.1 preview 2.
	private static let oldNames = [
		"Basso": "Windows Critical Stop", "Blow": "Windows Balloon", "Bottle": "Windows Default", "Frog": "Windows Error", "Funk": "Windows Exclamation",
		"Glass": "Windows Ding", "Hero": "tada", "Morse": "Windows Navigation Start", "Ping": "ding", "Pop": "Windows Pop-up Blocked",
		"Purr": "Windows Notify System Generic", "Sosumi": "chord", "Submarine": "Windows Background", "Tink": "Windows Information Bar",
	]
	private static let mistake = "Windows Exclamation"

	static let system = files(in: systemFolder)
		.filter { sound in !unsuitable.contains { sound.id.hasPrefix($0) } }
	#else
	private static let endings: Set = ["aif", "aiff", "flac", "mp3", "oga", "ogg", "opus", "wav"]

	/// Those of Ubuntu, which are also in the Flatpak, or the ones that every system has.
	private static let systemFolder: URL? = {
		let variable = ProcessInfo.processInfo.environment["XDG_DATA_DIRS"] ?? ""
		let folders = (variable.isEmpty ? "/usr/local/share:/usr/share" : variable).split(separator: ":")

		return ["Yaru", "freedesktop"].lazy
			.flatMap { theme in folders.map { URL(fileURLWithPath: "\($0)/sounds/\(theme)/stereo", isDirectory: true) } }
			.first { FileManager.default.fileExists(atPath: $0.path) }
	}()

	/// What was meant for the names of macOS, which the settings had until 2.1 preview 2.
	private static let oldNames = [
		"Basso": "dialog-error", "Blow": "trash-empty", "Bottle": "message", "Frog": "dialog-error", "Funk": "dialog-warning", "Glass": "complete",
		"Hero": "desktop-login", "Morse": "dialog-question", "Ping": "bell", "Pop": "audio-volume-change", "Purr": "message-new-email",
		"Sosumi": "device-removed", "Submarine": "message-new-instant", "Tink": "device-added",
	]
	private static let mistake = "dialog-warning"

	private static let titles = [
		("message", String(localized: "sound.message")), ("message-new-instant", String(localized: "sound.new-message")),
		("message-new-email", String(localized: "sound.mail")), ("bell", String(localized: "sound.bell")),
		("complete", String(localized: "sound.complete")), ("dialog-question", String(localized: "sound.question")),
		("dialog-warning", String(localized: "sound.warning")), ("dialog-error", String(localized: "sound.error")),
		("device-added", String(localized: "sound.device-added")), ("device-removed", String(localized: "sound.device-removed")),
		("power-plug", String(localized: "sound.plug")), ("power-unplug", String(localized: "sound.unplug")),
		("battery-low", String(localized: "sound.battery")), ("trash-empty", String(localized: "sound.trash")),
		("audio-volume-change", String(localized: "sound.volume")), ("desktop-login", String(localized: "sound.login")),
		("desktop-logoff", String(localized: "sound.logout")),
	]

	static let system: [Sound] = {
		let found = files(in: systemFolder)

		return titles.compactMap { name, title in found.first { $0.id == name }.map { Sound(id: name, title: title, file: $0.file) } }
	}()
	#endif

	/// Read again each time, because the user can change the folder while the application runs.
	static var own: [Sound] {
		files(in: ownFolder)
	}

	/// One of the user takes the place of one of the system with the same name.
	static func all(with own: [Sound]) -> [Sound] {
		own + system.filter { sound in !own.contains { $0.id == sound.id } }
	}

	/// The sound that is meant by a name in the settings, which can be one of macOS from before.
	static func sound(named name: String, in sounds: [Sound]) -> Sound? {
		sounds.first { $0.id == name } ?? oldNames[name].flatMap { current in sounds.first { $0.id == current } }
	}

	static func beep() {
		NSSound(named: mistake)?.play()
	}

	static func showOwnFolder() {
		try? FileManager.default.createDirectory(at: ownFolder, withIntermediateDirectories: true)
		ownFolder.showInFileManager()
	}

	private static func files(in folder: URL?) -> [Sound] {
		guard let folder, let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles) else { return [] }

		var names: Set<String> = []

		return files.filter { endings.contains($0.pathExtension.lowercased()) && !$0.hasDirectoryPath }
			.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
			.map { file in
				let name = file.deletingPathExtension().lastPathComponent
				let id = names.insert(name).inserted ? name : file.lastPathComponent

				return Sound(id: id, title: id, file: file)
			}
	}
}

/// For the shared sources: a sound by the name that is in the settings.
@MainActor
struct NSSound {
	private let sound: SwiftUI.NSSound

	init?(named name: String) {
		guard let sound = Sounds.sound(named: name, in: Sounds.all(with: Sounds.own)).flatMap({ SwiftUI.NSSound(contentsOf: $0.file, byReference: true) }) else { return nil }

		self.sound = sound
	}

	func play() {
		sound.play()
	}

	static func beep() {
		Sounds.beep()
	}
}
