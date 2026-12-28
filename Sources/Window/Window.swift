import Foundation
import SwiftUI
import TepGTK

// The one window. News, accounts and the server info are the pages of the Mac app; the transcript and the input field, which
// are AppKit there, are simple ones here.

enum WindowPage: String, Hashable, CaseIterable {
	case chat = "Chat", news = "News", files = "Files", accounts = "Accounts"

	var symbol: String {
		switch self {
		case .chat: "bubble.left.and.bubble.right"
		case .news: "newspaper"
		case .files: "folder"
		case .accounts: "person.2"
		}
	}
}

@MainActor @Observable
final class WindowModel {
	let app: AppModel
	var session: Session?
	var problem: String?
	var page: WindowPage? = .chat

	init() {
		let id = "wired-window"

		app = AppModel(settings: Settings(defaults: UserDefaults(suiteName: id)!), certificates: CertificateStore(applicationID: id),
			passwords: NoPasswords())
	}

	func connect(to address: String, login: String, password: String) async {
		guard let address = ServerAddress(address) else { return }

		let settings = app.settings

		settings.profile = Profile(nick: "Alex", status: "on Linux")

		do {
			let credentials = Credentials(login: login, password: password)
			let certificates = CertificateStore(applicationID: "wired-window")
			let login = try await Login(to: address, with: credentials, as: settings.profile, certificates: certificates)

			session = Session(login, address: address, credentials: credentials, settings: settings, certificates: certificates,
				alerts: app.alerts, reservedPaths: ReservedPaths())

			// To see how the transcript copes with a long chat.
			for number in 0..<(ProcessInfo.processInfo.environment["WIRED_LINES"].flatMap { Int($0) } ?? 0) {
				session?.publicChat.note("Line \(number) of a long chat, with enough text that some of the lines need a second row in a window of this width")
			}
		} catch {
			problem = error.localizedDescription
		}
	}
}

struct NoPasswords: PasswordStore {
	func password(for bookmark: Bookmark) async throws -> String { "" }
	func setPassword(_ password: String, for bookmark: Bookmark) async throws {}
}

struct WindowView: View {
	@Bindable var model: WindowModel

	var body: some View {
		if let session = model.session {
			NavigationSplitView {
				List(selection: $model.page) {
					Section(session.serverInfo.name) {
						ForEach(WindowPage.allCases, id: \.self) { page in
							Label(LocalizedStringKey(page.rawValue), systemImage: page.symbol).tag(page)
						}
					}
				}
				.navigationSplitViewColumnWidth(200)
			} detail: {
				switch model.page ?? .chat {
				case .chat: WindowChat(session: session, chat: session.publicChat)
				case .news: NewsView(model: model.app, session: session)
				case .files: WindowFiles(session: session)
				case .accounts: AccountsView(session: session, accounts: session.accounts)
				}
			}
		} else {
			Text(model.problem ?? "Connecting…").padding(40)
		}
	}
}

struct WindowChat: View {
	let session: Session
	@Bindable var chat: Chat
	@State private var draft = ""

	var body: some View {
		HStack(spacing: 0) {
			VStack(spacing: 0) {
				ScrollView {
					LazyVStack(alignment: .leading, spacing: 5) {
						ForEach(chat.transcript.entries) { entry in
							HStack(alignment: .firstTextBaseline, spacing: 8) {
								Text(entry.item.date, format: .dateTime.hour().minute()).font(.caption).foregroundStyle(.secondary)
								line(entry)
							}
							.contextMenu {
								Button("Copy") {}
							}
						}
					}
					.padding(12)
					.frame(maxWidth: .infinity, alignment: .leading)
				}
				.defaultScrollAnchor(.bottom)
				Divider()
				TextField("Message to everyone", text: $draft)
					.textFieldStyle(.roundedBorder)
					.onSubmit {
						session.submit(FormattedText(draft), in: chat)
						draft = ""
					}
					.padding(10)
			}
			Divider()
			List {
				Section("Here") {
					ForEach(chat.people) { person in
						VStack(alignment: .leading, spacing: 1) {
							Text(person.nick).fontWeight(.medium).foregroundStyle(person.isAdmin ? Color.red : Color.primary)
							Text(person.status).font(.caption).foregroundStyle(.secondary)
						}
					}
				}
			}
			.frame(width: 190)
		}
		.navigationTitle(session.serverInfo.name)
	}

	private func line(_ entry: Transcript.Entry) -> some View {
		switch entry.item.content {
		case .said(let text, let nick):
			Text("\(Text(verbatim: nick).fontWeight(.semibold).foregroundStyle(.tint))  \(Text(verbatim: text.string))")
		case .action, .event:
			Text(verbatim: entry.plainText).italic().foregroundStyle(.secondary)
		}
	}
}

struct WindowFiles: View {
	let session: Session
	@State private var selection: Set<String> = []

	private var files: [RemoteFile] { session.files.listings[session.files.folder]?.files ?? [] }

	var body: some View {
		Table(files, selection: $selection) {
			TableColumn("Name") { file in Label(file.name, systemImage: file.isFolder ? "folder" : "doc") }
			TableColumn("Size") { file in Text(file.sizeDescription) }
			TableColumn("Kind") { file in Text(file.kindDescription) }
		}
		.task { session.files.loadIfNeeded() }
	}
}

extension RemoteFile: Identifiable {
	var id: String { path }
}

@main @MainActor
struct WiredWindow {
	static func main() {
		let arguments = CommandLine.arguments
		let model = WindowModel()

		if arguments.count > 4, let page = WindowPage(rawValue: arguments[4]) {
			model.page = page
		}

		Task { await model.connect(to: arguments[1], login: arguments[2], password: arguments[3]) }

		let host = GTK4AppHost(applicationID: "com.zanka.wired.Window", title: "Wired Client", defaultWidth: 1000, defaultHeight: 640)

		_ = host.run { WindowView(model: model) }
	}
}
