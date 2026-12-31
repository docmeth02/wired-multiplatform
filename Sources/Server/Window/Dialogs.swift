import CDialogs
import Foundation
import UniformTypeIdentifiers

/// See Views/Alerts.swift of the Mac app. Asks with the dialogs of the system, which return with the answer.
@MainActor
final class AlertPrompter: Prompter {
	/// Files are not read again while the user answers something about them.
	private(set) static var isAsking = false

	fileprivate static func asking<Answer>(_ ask: () -> Answer) -> Answer {
		let wasAsking = isAsking

		isAsking = true
		defer { isAsking = wasAsking }

		return ask()
	}

	func confirms(_ question: Question) -> Bool {
		let texts = Texts(of: question)

		return Self.asking { wired_dialog_ask(texts.title, texts.text, texts.action, texts.alternative, texts.isDangerous, texts.needsAnswer) }
	}

	func refuse(name: String) {
		tell(String(localized: "The name “\(name)” cannot be used"), String(localized: "There is already an account with this name."))
	}

	/// Neither happens here, see OtherCopies.swift.
	func announceTakeover(from application: String) {}
	func report(_ copy: OtherCopy) {}

	func announceReset(replaced urls: [URL]) {
		tell(String(localized: "The reset is finished"), String(localized: "What was replaced is here:\n\(Self.paths(of: urls))"), of: urls)
	}

	func announceRestore(replaced urls: [URL], filesPath: String) {
		tell(String(localized: "The server is restored"), [
			String(localized: "All users log in with the password that they had at the time of the backup."),
			String(localized: "Shared folder: \((filesPath as NSString).abbreviatingWithTildeInPath)"),
			String(localized: "What was replaced is here:\n\(Self.paths(of: urls))"),
		].joined(separator: "\n\n"), of: urls)
	}

	func announceBackup(_ outcome: ServerBackup.Outcome) {
		let leftOut = String(localized: "Shared files that are not in it, because they are links or aliases, can’t be read or have names that begin with “._”: \(outcome.leftOut.formatted())")

		tell(String(localized: "The backup is finished"), ([Self.paths(of: [outcome.url])] + (outcome.leftOut > 0 ? [leftOut] : [])
			+ [String(localized: "Keep it in a safe place: it has the password hashes of all accounts and the private key of the server.")])
			.joined(separator: "\n\n"), of: [outcome.url])
	}

	func announceRecovery(unused urls: [URL], isRunning: Bool, isRestore: Bool) {
		let explanation = String(localized: "The application or the Mac stopped before it was finished. The files were put back, and everything is as it was before.")
		let unused = String(localized: "What the server wrote meanwhile is not used, but still here:\n\(Self.paths(of: urls))")
		let state = isRunning ? String(localized: "The server is running.") : String(localized: "The server is not running.")

		tell(isRestore ? String(localized: "Restoring the server was interrupted") : String(localized: "A reset of the server was interrupted"),
			([explanation + " " + state] + (urls.isEmpty ? [] : [unused])).joined(separator: "\n\n"), of: urls)
	}

	private static func paths(of urls: [URL]) -> String {
		urls.map { ($0.path as NSString).abbreviatingWithTildeInPath }.joined(separator: "\n")
	}

	/// And shows the first of them if the user wants to.
	private func tell(_ title: String, _ text: String, of urls: [URL]) {
		guard let url = urls.first else { return tell(title, text) }

		if Self.asking({ wired_dialog_ask(title, text, String(localized: "Show in Finder"), String(localized: "OK"), false, false) }) {
			url.showInFileManager()
		}
	}

	func triesAgain(after error: any Error) -> Bool {
		let error = error as NSError

		return Self.asking {
			wired_dialog_ask(error.localizedDescription, error.localizedRecoverySuggestion ?? "", String(localized: "Try Again"), String(localized: "Quit"), false, true)
		}
	}

	/// The section for backups has the options, as the dialogs of the system have no place for them.
	func placeForBackup(named name: String, sizeOfFiles: @escaping @Sendable () throws -> UInt64) async -> BackupPlace? {
		guard let folder = chooseBackupFolder() else { return nil }

		BackupChoices.folder = folder

		return BackupPlace(url: folder.appending(path: BackupChoices.usableName(name)), includesFiles: BackupChoices.includesFiles)
	}

	/// A backup is an ordinary folder here.
	func backupToRestore() async -> URL? {
		let url = chooseBackupFolder()

		BackupChoices.folder = url?.deletingLastPathComponent() ?? BackupChoices.folder

		return url
	}

	private func chooseBackupFolder() -> URL? {
		let panel = NSOpenPanel()

		panel.canChooseDirectories = true
		panel.canChooseFiles = false
		panel.directoryURL = BackupChoices.folder

		guard let path = Self.path(in: panel) else { return nil }

		let url = URL(filePath: path)

		// The server takes none on another computer in Windows, and neither do the calls for its files. They need the path of the URL,
		// as the one of the dialog has backslashes there.
		guard (try? Files.realPath(url.path)) != nil else {
			tell(String(localized: "“\(path)” can’t be used"),
				String(localized: "Choose a folder on a drive of this computer. A backup can be copied to and from another computer like any other folder."))

			return nil
		}

		return url
	}

	fileprivate static func path(in panel: NSSavePanel) -> String? {
		guard let path = asking({ wired_dialog_choose_path(panel.kind, panel.directoryURL?.path, panel.nameFieldStringValue) }) else { return nil }

		defer { free(path) }

		return String(cString: path)
	}

	func show(_ error: any Error) {
		let error = error as NSError

		tell(error.localizedDescription, error.localizedRecoverySuggestion ?? "")
	}

	private func tell(_ title: String, _ text: String) {
		_ = Self.asking { wired_dialog_ask(title, text, String(localized: "OK"), nil, false, false) }
	}

	func password(forAdministrator name: String) -> String? {
		password(String(localized: "The account “\(name)” can administer the server and has no password. The server does not start until you set one."))
	}

	func newPassword(forAdministrator name: String) -> String? {
		password(String(localized: "The account “\(name)” gets this password. The reset begins when you set it."))
	}

	/// Asks twice, until both are the same.
	private func password(_ explanation: String) -> String? {
		var text = explanation

		while let (password, repeated) = passwords(text) {
			if password.isEmpty {
				text = String(localized: "The password must not be empty.")
			} else if password != repeated {
				text = String(localized: "The two passwords are not the same.")
			} else {
				return password
			}
		}

		return nil
	}

	private func passwords(_ text: String) -> (String, String)? {
		var password: UnsafeMutablePointer<CChar>?, repeated: UnsafeMutablePointer<CChar>?

		defer {
			free(password)
			free(repeated)
		}

		guard Self.asking({
			wired_dialog_ask_passwords(String(localized: "Choose an administrator password"), text, String(localized: "Password"),
				String(localized: "Repeat password"), String(localized: "Set Password"), String(localized: "Cancel"), &password, &repeated)
		}), let password, let repeated else { return nil }

		return (String(cString: password), String(cString: repeated))
	}
}

/// What a question says, and which of its answers is the one that changes something.
private struct Texts {
	let title: String
	let text: String
	let action: String
	let alternative: String
	var isDangerous = false
	/// Both answers change something, so there is none for the Escape key.
	var needsAnswer = false

	init(of question: Question) {
		switch question {
		case .importInstallation(let path):
			title = String(localized: "Do you want to import your existing Wired Classic server?")
			text = String(localized: "The settings, accounts, news and files in \(path) are copied. The original is not changed.")
			action = String(localized: "Import")
			alternative = String(localized: "Start New")
			needsAnswer = true
		case .restartAfterUpdate(let storesChat):
			title = String(localized: "Do you want to restart the server?")
			text = String(localized: "It still runs from the previous version of the application. A restart disconnects all users.") + (storesChat ? "\n\n"
				+ String(localized: "The new version stores the public chat for some days, also what people with old clients say. Please tell them, or switch it off under Advanced.") : "")
			action = String(localized: "Restart")
			alternative = String(localized: "Later")
		case .restartAfterChange:
			title = String(localized: "Do you want to restart the server?")
			text = String(localized: "Some of your changes take effect only after a restart, which disconnects all users.")
			action = String(localized: "Restart")
			alternative = String(localized: "Later")
		case .quitWithoutSaving:
			title = String(localized: "Do you want to quit without saving?")
			text = String(localized: "Your last changes would be lost.")
			action = String(localized: "Quit")
			alternative = String(localized: "Cancel")
			isDangerous = true
		case .changedByOthers(let file):
			title = String(localized: "“\(file)” was changed by another program")
			text = String(localized: "Your changes can be added to the current file. Where both changed the same setting, yours is used.")
			action = String(localized: "Add My Changes")
			alternative = String(localized: "Discard My Changes")
			needsAnswer = true
		case .replaceCertificate:
			title = String(localized: "Do you want to replace the certificate?")
			text = String(localized: "The server creates a new one with another fingerprint when it starts. Users who know the old one will be warned. A running server is restarted.")
			action = String(localized: "Replace")
			alternative = String(localized: "Cancel")
			isDangerous = true
		case .deleteAccount(let name):
			title = String(localized: "Are you sure you want to delete “\(name)”?")
			text = String(localized: "This cannot be undone.")
			action = String(localized: "Delete")
			alternative = String(localized: "Cancel")
			isDangerous = true
		case .reset(let kind, let contents):
			title = kind.question
			text = [kind.list(of: contents), kind.explanation(for: contents), String(localized: "Nothing is deleted: what is replaced goes to a folder with the date. The shared files are not touched. A running server is restarted, which disconnects all users.")]
				.joined(separator: "\n\n")
			action = kind == .settings ? String(localized: "Restore") : String(localized: "Reset")
			alternative = String(localized: "Cancel")
			isDangerous = true
		case .restore(let contents):
			title = String(localized: "Do you want to restore “\(contents.name)” from this backup?")
			text = [contents.list, contents.effects, String(localized: "All of this replaces what the server has now. Nothing is deleted: what is replaced goes to a folder with the date. Shared files that are there already stay. A running server is restarted, which disconnects all users.")]
				.joined(separator: "\n\n")
			action = String(localized: "Restore Server")
			alternative = String(localized: "Cancel")
			isDangerous = true
		}
	}
}

/// What the pages of the Mac app set of the dialogs for files.
class NSSavePanel {
	var directoryURL: URL?
	var nameFieldStringValue = ""

	fileprivate var kind: wired_dialog_kind { WIRED_DIALOG_SAVE }
}

final class NSOpenPanel: NSSavePanel {
	/// Only pictures are asked for.
	var allowedContentTypes: [UTType] = []
	var canChooseDirectories = false
	var canChooseFiles = true
	var canCreateDirectories = false

	fileprivate override var kind: wired_dialog_kind { canChooseDirectories ? WIRED_DIALOG_FOLDER : WIRED_DIALOG_PICTURE }
}

@MainActor
func choose(_ panel: NSSavePanel, then use: @escaping (URL) -> Void) {
	if let path = AlertPrompter.path(in: panel) {
		use(URL(filePath: path))
	}
}
