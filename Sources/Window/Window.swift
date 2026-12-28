import Foundation
import SwiftUI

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
	var page: WindowPage? = .chat

	/// The window shows one server.
	var session: Session? { app.sessions.first }

	init() {
		let id = "wired-window"

		app = AppModel(settings: Settings(defaults: UserDefaults(suiteName: id)!), certificates: CertificateStore(applicationID: id),
			passwords: NoPasswords())
	}

	/// The Mac app has a page for each bookmark, where another password can be entered. Here the form is for that.
	var refusedBookmark: Bookmark? { app.availableBookmarks.first { app.refusal(of: $0) != nil } }

	func fillInRefusedBookmark() {
		guard let bookmark = refusedBookmark else { return }

		app.form = AppModel.Form(address: bookmark.address.displayName, login: bookmark.loginOrGuest, password: "")
	}

	/// For the scripts that take images.
	func connect(to address: String, login: String, password: String) async {
		app.settings.profile = Profile(nick: "Alex", status: "Trial")
		app.form = AppModel.Form(address: address, login: login, password: password)
		app.connect()

		await addLines(ProcessInfo.processInfo.environment["WIRED_LINES"].flatMap { Int($0) } ?? 0)
	}
}

extension WindowModel {
	/// To see how the transcript copes with a long chat.
	fileprivate func addLines(_ count: Int) async {
		guard count > 0 else { return }

		while session == nil { try? await Task.sleep(for: .milliseconds(50)) }

		guard let chat = session?.publicChat else { return }

		while chat.isLoading || chat.people.isEmpty { try? await Task.sleep(for: .milliseconds(50)) }

		for number in 0..<count {
			let text = "Line \(number) 🐧 with a link to https://github.com/docmeth02/wired and enough text that some of the lines need a second row in a window of this width"

			_ = chat.receive(Chat.Line(userID: chat.people[number % chat.people.count].id, text: text, isAction: number % 10 == 9))
		}
	}
}

/// Passwords of bookmarks can't be saved yet. Without one, a bookmark works for guests.
struct NoPasswords: PasswordStore {
	func password(for bookmark: Bookmark) async throws -> String { "" }

	func setPassword(_ password: String, for bookmark: Bookmark) async throws {
		if !password.isEmpty { throw KeychainError() }
	}
}

struct WindowView: View {
	@Bindable var model: WindowModel

	var body: some View {
		content.modifier(WindowAlerts(alerts: model.app.alerts))
	}

	@ViewBuilder private var content: some View {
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
			VStack(spacing: 0) {
				if let bookmark = model.refusedBookmark, let reason = model.app.refusal(of: bookmark) {
					Text(verbatim: "\(bookmark.label): \(reason)").foregroundStyle(.red).padding(.top, 24).padding(.horizontal, 24)
				}

				StartView(model: model.app)
			}
			.onChange(of: model.refusedBookmark?.id) { model.fillInRefusedBookmark() }
		}
	}
}

/// As in Views/MainView.swift, where it is private.
private struct WindowAlerts: ViewModifier {
	let alerts: AlertQueue

	func body(content: Content) -> some View {
		content
			.alert(alerts.failure?.title ?? "", isPresented: isPresented(alerts.failure), presenting: alerts.failure) { _ in
				Button("OK") {}
			} message: { failure in
				Text(failure.message)
			}
			.alert(certificateTitle, isPresented: isPresented(alerts.certificateQuestion), presenting: alerts.certificateQuestion) { question in
				Button("Disconnect", role: .cancel) {}
				Button("Accept New Certificate", role: .destructive) { question.accept() }
			} message: { question in
				Text(verbatim: "\(question.change.knownFingerprint)\n→ \(question.change.newFingerprint)")
			}
	}

	private var certificateTitle: String {
		guard let change = alerts.certificateQuestion?.change else { return "" }

		return String(localized: "The certificate of \(change.address.displayName) has changed")
	}

	private func isPresented<Value>(_ value: Value?) -> Binding<Bool> {
		let isPresented = value != nil

		return Binding(get: { isPresented }, set: { newValue in
			if isPresented, !newValue {
				alerts.dismiss()
			}
		})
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
								Text(entry.date, format: .dateTime.hour().minute()).font(.caption).foregroundStyle(.secondary).lineLimit(1).fixedSize()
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
				TextField(String(localized: "Message to everyone"), text: $draft)
					.textFieldStyle(.roundedBorder)
					.onSubmit {
						session.submit(draft, in: chat)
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
		Text(Self.text(of: entry)).textSelection(.enabled)
	}

	/// As in Views/LinkedText.swift, where it is private.
	private static func withLinks(_ text: String) -> AttributedString {
		var result = AttributedString()
		var position = text.startIndex

		for link in TextLink.all(in: text) {
			var linkText = AttributedString(text[link.range])

			linkText.link = link.url
			linkText.underlineStyle = .single
			result += AttributedString(text[position..<link.range.lowerBound]) + linkText
			position = link.range.upperBound
		}

		return result + AttributedString(text[position...])
	}

	/// All in one text: the name bold and in its colour, the links as links.
	private static func text(of entry: Transcript.Entry) -> AttributedString {
		switch entry.content {
		case .said(let text, let nick):
			var name = AttributedString(nick + "  ")

			name.font = .system(size: 14, weight: .semibold)
			name.foregroundColor = Color(nsColor: Avatar.textColor(of: nick))

			return name + withLinks(text)
		case .action, .event:
			var text = AttributedString(entry.plainText)

			text.foregroundColor = .secondary

			return text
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
