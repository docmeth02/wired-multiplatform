import SwiftUI

/// The application: the window of the Mac app, with pages of its own where that uses AppKit.
struct WindowApp: App {
	@NSApplicationDelegateAdaptor private var delegate: AppDelegate

	var body: some Scene {
		Window("Wired Classic", id: "main") {
			MainView(model: delegate.model.app)
				.modifier(QuitQuestion(delegate: delegate))
				.modifier(UploadDialog())
				.modifier(EmojiPicking())
				.modifier(PreviewWindows(previews: delegate.model.app.previews))
				.modifier(UpdateNotice(updates: delegate.model.updates))
		}
		.defaultSize(width: 1180, height: 760)
		.commands { WiredCommands(model: delegate.model.app) }

		WindowGroup("Preview", id: PreviewWindows.id, for: Previews.Preview.ID.self) { $id in
			PreviewView(previews: delegate.model.app.previews, id: id)
		}
		.defaultSize(width: 640, height: 700)

		SwiftUI.Settings {
			SettingsView(model: delegate.model.app, updates: delegate.model.updates)
		}
		.defaultSize(SettingsView.size)
	}
}

/// The server that a script starts the application with, to take images.
struct StartConnection {
	let address: String
	let login: String
	let password: String
	let page: String

	/// For tests. On Windows, the launcher takes the arguments.
	static let given: StartConnection? = {
		#if os(Windows)
		let environment = ProcessInfo.processInfo.environment

		return environment["WIRED_ADDRESS"].map { address in
			StartConnection(address: address, login: environment["WIRED_LOGIN"] ?? "", password: environment["WIRED_PASSWORD"] ?? "",
				page: environment["WIRED_PAGE"] ?? "")
		}
		#else
		let arguments = CommandLine.arguments

		return arguments.count > 3 ? StartConnection(address: arguments[1], login: arguments[2], password: arguments[3],
			page: arguments.count > 4 ? arguments[4] : "") : nil
		#endif
	}()
}

@MainActor
final class WindowModel {
	let app: AppModel
	let updates: Updates
	private let presenter = SystemEventPresenter()

	/// Tests have settings of their own.
	private static let testID = ProcessInfo.processInfo.environment["WIRED_ID"]

	init() {
		let id = Self.testID ?? "wired-window"

		let defaults = UserDefaults(suiteName: id)!

		updates = Updates(defaults: defaults)
		app = AppModel(settings: Settings(defaults: defaults), certificates: CertificateStore(applicationID: id),
			passwords: Keychain(service: id), pictureCache: PictureCache(folder: PictureCache.usualFolder),
			memberIconCache: MemberIconCache(folder: MemberIconCache.usualFolder), eventPresenter: presenter, connectsAtStart: true)
		presenter.open = { [app] page in app.open(page) }
	}

	func start() async {
		// This changes the profile.
		if Self.testID != nil, let start = StartConnection.given {
			await connect(to: start)
		} else {
			await app.connectAtStart()
		}
	}

	private func connect(to start: StartConnection) async {
		app.settings.profile = Profile(nick: "Alex", status: "Making tea")

		if let path = ProcessInfo.processInfo.environment["WIRED_PICTURE"] {
			app.settings.profile.image = await Icon.data(from: URL(fileURLWithPath: path))
		}

		app.form = AppModel.Form(address: start.address, login: start.login, password: start.password)
		app.connect()

		while app.sessions.isEmpty {
			guard app.isConnecting, (try? await Task.sleep(for: .milliseconds(50))) != nil else { return }
		}

		let session = app.sessions[0]

		app.show(SessionPage(named: start.page), of: session)
		await addLines(ProcessInfo.processInfo.environment["WIRED_LINES"].flatMap { Int($0) } ?? 0, to: session.publicChat)
	}

	/// To see how the transcript copes with a long chat.
	private func addLines(_ count: Int, to chat: Chat) async {
		guard count > 0 else { return }

		while chat.isLoading || chat.people.isEmpty { try? await Task.sleep(for: .milliseconds(50)) }

		for number in 0..<count {
			let text = "Line \(number) 🐧 with a link to https://github.com/docmeth02/wired and enough text that some of the lines need a second row in a window of this width"

			_ = chat.receive(Chat.Line(userID: chat.people[number % chat.people.count].id, text: FormattedText(text), isAction: number % 10 == 9))
		}
	}
}

private extension SessionPage {
	init(named name: String) {
		let pages: [String: SessionPage] = ["Messages": .messages, "News": .news, "Boards": .boards, "Files": .files, "Search": .search,
			"Transfers": .transfers, "Accounts": .accounts, "Codes": .codes, "Pages": .pages, "Applications": .applications, "Connects": .connects,
			"NewFiles": .newFiles, "ServerSettings": .serverSettings, "Monitor": .monitor, "EventLog": .eventLog]

		self = pages[name] ?? .chat
	}
}
