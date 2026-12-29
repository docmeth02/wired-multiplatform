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

	/// Nor these, see ServerReset.swift.
	func newPassword(forAdministrator name: String) -> String? { nil }
	func announceReset(replaced urls: [URL]) {}
	func announceRecovery(unused urls: [URL], isRunning: Bool) {}
	func triesAgain(after error: any Error) -> Bool { false }

	func show(_ error: any Error) {
		let error = error as NSError

		tell(error.localizedDescription, error.localizedRecoverySuggestion ?? "")
	}

	private func tell(_ title: String, _ text: String) {
		_ = Self.asking { wired_dialog_ask(title, text, String(localized: "OK"), nil, false, false) }
	}

	/// Asks twice, until both are the same.
	func password(forAdministrator name: String) -> String? {
		var text = String(localized: "The account “\(name)” can administer the server and has no password. The server does not start until you set one.")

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
		case .reset: preconditionFailure("The pages offer no reset")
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
	guard let path = AlertPrompter.asking({ wired_dialog_choose_path(panel.kind, panel.directoryURL?.path, panel.nameFieldStringValue) }) else { return }

	defer { free(path) }

	use(URL(filePath: String(cString: path)))
}
