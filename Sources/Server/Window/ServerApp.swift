import SwiftUI
#if os(Windows)
import TepWinUI
#else
import TepGTK
#endif

/// See Views/ServerScene.swift of the Mac app.
struct ServerApp: App {
	@NSApplicationDelegateAdaptor private var delegate: ServerDelegate

	var body: some Scene {
		Window("Wired Classic Server", id: "main") {
			ServerView(model: delegate.model)
		}
		.defaultSize(width: 1040, height: 700)
		.commands { ServerCommands(model: delegate.model) }
	}
}

/// See Views/MainView.swift of the Mac app. Sheets have to be told here that they are as large as what is in them, and switches
/// that are not in a form are checkboxes only on the Mac.
private struct ServerView: View {
	let model: ServerModel

	var body: some View {
		NavigationSplitView {
			PageList(model: model)
				.toolbar(removing: .sidebarToggle)
				.navigationSplitViewColumnWidth(min: 170, ideal: 200, max: 280)
		} detail: {
			page
				.navigationTitle(Text(model.page.title))
		}
		.frame(minWidth: 720, minHeight: 480)
		.sheet(isPresented: .constant(model.progress != nil)) {
			ProgressSheet(message: model.progress ?? "", operation: model.operation)
				.presentationSizing(.fitted)
		}
	}

	@ViewBuilder
	private var page: some View {
		switch model.page {
		case .overview: OverviewView(model: model)
		case .accounts:
			AccountsView(model: model, accounts: model.accounts)
				.toggleStyle(.checkbox)
		case .general: GeneralPage(model: model, config: model.config)
		case .advanced: AdvancedPage(config: model.config, accounts: model.accounts)
		case .system: SystemPage(model: model, config: model.config)
		case .log: LogView(log: model.log)
		}
	}
}

private struct ServerCommands: Commands {
	let model: ServerModel

	var body: some Commands {
		CommandGroup(replacing: .newItem) {}
		CommandMenu("Server") {
			Button(model.status.isRunning ? "Stop" : "Start") { model.startOrStop() }
				.disabled(!model.canStartOrStop)
			Button("Restart") { model.restart() }
				.disabled(!model.canControl)

			Divider()

			Button("Reload Configuration") { model.reloadConfiguration() }
				.keyboardShortcut("r")
				.disabled(!model.canControl)
			Button("Register With Trackers") { model.registerWithTrackers() }
				.disabled(!model.canControl)
			Button("Index Files") { model.indexFiles() }
				.disabled(!model.canControl)

			Divider()

			Button("Save Changes") { model.save() }
				.keyboardShortcut("s")

			Divider()

			Button("Show Data Folder") { model.showDataFolder() }
			Button("Show Files Folder") { model.showFilesFolder() }
		}
	}
}

/// Creates the data folder at the start, reads the files again when the user returns, and saves before quitting.
@MainActor
final class ServerDelegate: NSApplicationDelegate, TepApplicationDelegateInitializable {
	let model: ServerModel

	nonisolated init() {
		AppLanguage.apply()
		model = MainActor.assumeIsolated { ServerModel(prompter: AlertPrompter()) }
	}

	func applicationDidFinishLaunching(_ notification: Notification) {
		model.quit = { NSApplication.shared.terminate(nil) }
		model.finishQuitting = { NSApplication.shared.reply(toApplicationShouldTerminate: true) }

		// The window is there before the first question.
		Task {
			model.open()
			await showPageOfTest()
		}
	}

	func applicationDidBecomeActive(_ notification: Notification) {
		if !AlertPrompter.isAsking {
			model.reload()
		}
	}

	func applicationShouldTerminate(_ application: NSApplication) -> NSApplication.TerminateReply {
		// The question before the last answer is still open.
		if AlertPrompter.isAsking { return .terminateCancel }

		return switch model.mayQuit() {
		case .now: .terminateNow
		case .later: .terminateLater
		case .cancel: .terminateCancel
		}
	}

	/// A script names the page of which it takes an image.
	private func showPageOfTest() async {
		guard WCSettings.hasCustomDataPath(), let name = ProcessInfo.processInfo.environment["WIRED_PAGE"],
			let page = ServerModel.Page.allCases.first(where: { "\($0)" == name }) else { return }

		while !model.isLoaded { try? await Task.sleep(for: .milliseconds(50)) }

		model.show(page)
	}
}

extension NSApplication {
	var applicationIconImage: NSImage {
		#if os(Windows)
		let picture: URL? = StoredFile.programFolder.appending(path: "com.zanka.WiredClassicServer.png")
		#else
		let picture = Bundle.module.url(forResource: "com.zanka.WiredClassicServer", withExtension: "png")
		#endif

		return picture.flatMap(NSImage.init(contentsOf:)) ?? NSImage()
	}
}

extension Image {
	/// The class of this name in the model.
	init(nsImage: NSImage) {
		self = nsImage.image ?? Image(systemName: "server.rack")
	}
}

#if os(Windows)
/// Called by TepWinUI.Launcher.exe, which has the window.
@_cdecl("wired_server_window_create_session")
public func createServerWindowSession() -> UInt64 {
	TepUIThread.withUIThread {
		writeErrors(toFileIn: "wired-server-window")

		return TepWinUISessionRegistry.shared.createAppSession(ServerApp())
	} ?? 0
}
#else
@main @MainActor
struct WiredServerWindow {
	static func main() {
		let host = GTK4AppHost(applicationID: "com.zanka.WiredClassicServer", title: "Wired Classic Server")

		_ = host.run(app: ServerApp())
	}
}
#endif
