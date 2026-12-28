import SwiftUI
import UniformTypeIdentifiers

/// The counterpart of Views/ChatView.swift, whose text and field are AppKit views.
struct ChatView: View {
	let model: AppModel
	let session: Session
	@Bindable var chat: Chat

	@State private var savedText: PlainText?
	@State private var failure: String?

	var body: some View {
		SplitPage(settings: model.settings, pane: .people) {
			VStack(spacing: 0) {
				TranscriptView(transcript: chat.transcript, look: model.settings.chatLook, firstUnreadID: chat.firstUnreadID,
					controller: chat.transcriptController)
					.overlay(alignment: .bottom) { newLinesButton }
				Divider()
				InputField(text: $chat.draft, prompt: prompt, note: chat.refusal, characterLimit: ChatInput.characterLimit, onKey: receive)
					.disabled(chat.hasEnded)
			}
		} side: {
			if let person = session.inspectedPerson, chat.contains(person) {
				UserInfoView(model: model, session: session, person: person)
			} else {
				PeopleView(model: model, session: session, chat: chat)
			}
		}
		// A chat has a text and a field of its own.
		.id(chat.chatID)
		.navigationSubtitle(subtitle)
		.toolbar {
			ToolbarItemGroup {
				personButtons

				if !chat.isPublic {
					InviteMenu(session: session, chat: chat)
						.labelStyle(.titleAndIcon)

					Button(chat.hasEnded ? "Close" : "Leave") { model.leave(chat, of: session) }
				}

				moreMenu
			}
		}
		.fileExporter(isPresented: Binding { savedText != nil } set: { if !$0 { savedText = nil } }, document: savedText,
			contentType: .plainText, defaultFilename: session.name) { result in
			if case .failure(let error) = result {
				failure = error.localizedDescription
			}
		}
		.alert(failure ?? "", isPresented: Binding { failure != nil } set: { if !$0 { failure = nil } }) {
			Button("OK") {}
		}
	}

	@ViewBuilder
	private var newLinesButton: some View {
		if chat.newLineCount > 0 {
			Button("\(chat.newLineCount) new", systemImage: "arrow.down", action: chat.transcriptController.scrollToEnd)
				.labelStyle(.titleAndIcon)
				.buttonStyle(.borderedProminent)
				.buttonBorderShape(.capsule)
				.help("Scroll to the end of the chat")
				.padding(.bottom, 10)
		}
	}

	private var subtitle: String {
		let topic = chat.topic.flatMap { $0.text.isEmpty ? nil : $0 }

		if chat.isPublic {
			return topic.map { String(localized: "\($0.text) · set by \($0.nick)") } ?? ""
		} else {
			let names = chat.names(in: session)
			let topic = topic?.text ?? String(localized: "no topic")

			return names.isEmpty ? String(localized: "With nobody · \(topic)") : String(localized: "With \(names) · \(topic)")
		}
	}

	private var prompt: String {
		if chat.hasEnded {
			String(localized: "The private chat has ended")
		} else if !session.isConnected {
			String(localized: "Not connected")
		} else if chat.isPublic {
			String(localized: "Message to everyone")
		} else {
			message(to: chat.names(in: session))
		}
	}

	private func message(to names: String) -> String {
		names.isEmpty ? String(localized: "Message to nobody") : String(localized: "Message to \(names)")
	}

	// MARK: - Actions

	/// What can be done with the selected user.
	@ViewBuilder
	private var personButtons: some View {
		let person = chat.selectedPerson

		Button("Send Message", systemImage: "envelope") {
			if let person {
				session.showConversation(with: person)
			}
		}
		.help("Send a private message to the selected user")
		.disabled(person.map(session.canWrite) != true)

		Button("Get Info", systemImage: "info.circle") { session.inspect(person) }
			.help("Show the details of the selected user")
			.disabled(person == nil || !session.canInspect)
	}

	private var moreMenu: some View {
		Menu("More", systemImage: "ellipsis") {
			if chat.isPublic, let person = chat.selectedPerson {
				Section(person.nick) {
					PersonActions(model: model, session: session, person: person)
				}
			}

			Button("Topic…") { model.sheet = .topic(session, chat) }

			if chat.isPublic {
				Button("Server Info") { model.sheet = .serverInfo(session) }
			}

			Button("Save Chat…") { savedText = PlainText(text: chat.transcript.plainText) }
		}
		.menuIndicator(.hidden)
		.accessibilityLabel("More")
	}

	private func receive(_ key: InputField.Key) -> Bool {
		switch key {
		case .send:
			session.submit(chat.draft, in: chat)

		case .sendAction:
			if !chat.draft.isEmpty {
				session.submit("/me \(chat.draft)", in: chat)
			}

		case .clear:
			chat.clearDraft()

		case .complete:
			guard let completion = ChatInput.completion(of: chat.draft, nicks: chat.people.map(\.nick)) else { return false }

			chat.draft = completion

		case .previous:
			guard let text = chat.history.previous(current: chat.draft) else { return false }

			chat.draft = text

		case .next:
			guard let text = chat.history.next() else { return false }

			chat.draft = text

		case .scroll(let target):
			chat.transcriptController.scroll(to: target)
		}

		return true
	}
}

/// Invites users of the public chat to a private one.
struct InviteMenu: View {
	let session: Session
	let chat: Chat

	var body: some View {
		Menu("Invite", systemImage: "plus") {
			ForEach(session.publicChat.people.filter { !chat.contains($0) }) { person in
				Button(person.nick) { session.invite(person, to: chat) }
			}
		}
		.disabled(chat.hasEnded || !session.isConnected)
	}
}

/// A chat as a file. There is no rich text outside of macOS.
private struct PlainText: FileDocument {
	static let readableContentTypes = [UTType.plainText]

	var text: String

	init(text: String) {
		self.text = text
	}

	init(configuration: ReadConfiguration) throws {
		text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
	}

	func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
		FileWrapper(regularFileWithContents: Data(text.utf8))
	}
}
