import SwiftUI

/// The counterpart of the one in Views/MainScene.swift: connects at the start, and asks before it ends the connections.
@MainActor @Observable
final class AppDelegate: NSApplicationDelegate, TepApplicationDelegateInitializable {
	struct Question: Identifiable {
		enum Kind {
			case quit(losesChanges: Bool, transferCount: Int)
			case password(any Error)
		}

		let id = UUID()
		let kind: Kind
	}

	/// How long the application waits for the keyring before it ends.
	private static let savingTimeLimit = Duration.seconds(10)

	let model: WindowModel
	/// What must be answered before the application ends.
	var question: Question?

	nonisolated init() {
		model = MainActor.assumeIsolated { WindowModel() }
	}

	func applicationDidFinishLaunching(_ notification: Notification) {
		NSWorkspace.shared.onRevealFileURLs = { $0.first?.showInFileManager() }

		let widths = model.app.settings.widths, info = SidePane.fileInfo.rawValue

		// The buttons are wider here. The user can still change it.
		if widths[info] == nil {
			model.app.settings.widths[info] = 290
		}

		Task { await model.start() }
	}

	func applicationWillTerminate(_ notification: Notification) {
		model.app.settings.statistics.saveNow()
		model.app.removePreviews()
		// Foundation only writes them when it is told to, also those of a suite.
		UserDefaults.standard.synchronize()
	}

	func applicationShouldTerminate(_ application: NSApplication) -> NSApplication.TerminateReply {
		if model.app.mustConfirmEnd(of: model.app.sessions) {
			question = Question(kind: .quit(losesChanges: model.app.sessions.contains { $0.hasUnsavedChanges },
				transferCount: model.app.runningTransferCount))

			return .terminateLater
		}

		model.app.unfinishedEdits.save()

		guard model.app.isSavingPasswords else { return .terminateNow }

		savePasswords()

		return .terminateLater
	}

	func answer(_ question: Question, quits: Bool) {
		// Only the first answer counts: closing the question is one as well.
		guard question.id == self.question?.id else { return }

		self.question = nil

		guard quits else { return reply(false) }

		switch question.kind {
		case .quit:
			model.app.unfinishedEdits.save()
			savePasswords()
		case .password:
			reply(true)
		}
	}

	private func savePasswords() {
		let saving = model.app.finishSavingPasswords(within: Self.savingTimeLimit)

		Task {
			if let error = await saving.value {
				question = Question(kind: .password(error))
			} else {
				reply(true)
			}
		}
	}

	private func reply(_ quits: Bool) {
		NSApplication.shared.reply(toApplicationShouldTerminate: quits)
	}

	/// What happens to the transfers when their connections end.
	static func transferWarning(_ count: Int) -> String? {
		count > 0 ? String(localized: "\(count) transfers are running and will be stopped.") : nil
	}
}

struct QuitQuestion: ViewModifier {
	let delegate: AppDelegate

	func body(content: Content) -> some View {
		content
			.alert(title, isPresented: isAsking, presenting: delegate.question) { question in
				Button("Quit", role: isDestructive(question) ? .destructive : nil) { delegate.answer(question, quits: true) }
				Button("Cancel", role: .cancel) { delegate.answer(question, quits: false) }
			} message: { question in
				switch question.kind {
				case .quit(let losesChanges, let transferCount): Text(consequences(losesChanges: losesChanges, transferCount: transferCount))
				case .password(let error): Text(error.fullDescription)
				}
			}
	}

	private func consequences(losesChanges: Bool, transferCount: Int) -> String {
		let loss = losesChanges ? String(localized: "The changes that are not saved will be lost.") :
			String(localized: "Quitting will disconnect you from all servers.")

		return [loss, AppDelegate.transferWarning(transferCount)].compactMap { $0 }.joined(separator: " ")
	}

	private var title: LocalizedStringKey {
		if case .password = delegate.question?.kind {
			"A password could not be saved. Do you want to quit anyway?"
		} else {
			"Are you sure you want to quit?"
		}
	}

	/// Closing the question without a button, such as with the Escape key, is a no. A button can come after this.
	private var isAsking: Binding<Bool> {
		Binding {
			delegate.question != nil
		} set: { isShown in
			guard !isShown, let question = delegate.question else { return }

			Task { delegate.answer(question, quits: false) }
		}
	}

	private func isDestructive(_ question: AppDelegate.Question) -> Bool {
		if case .quit(losesChanges: false, _) = question.kind { false } else { true }
	}
}
