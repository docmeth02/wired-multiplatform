import SwiftUI
import UniformTypeIdentifiers

/// The counterpart of Views/ChatView.swift, whose text and field are AppKit views.
struct ChatView: View {
	let model: AppModel
	let session: Session
	@Bindable var chat: Chat

	@State private var savedChat: SavedChat?
	@State private var failure: String?

	var body: some View {
		SplitPage(settings: model.settings, pane: .people) {
			VStack(spacing: 0) {
				if let search = chat.transcriptController.search {
					FindBar(search: search, chat: chat)
					Divider()
				}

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
		.fileExporter(isPresented: Binding { savedChat != nil } set: { if !$0 { savedChat = nil } }, document: savedChat,
			contentType: savedChat?.type ?? .plainText, defaultFilename: savedName) { result in
			if case .failure(let error) = result {
				failure = error.localizedDescription
			}
		}
		.alert(failure ?? "", isPresented: Binding { failure != nil } set: { if !$0 { failure = nil } }) {
			Button("OK") {}
		}
	}

	/// The server may have chosen its name, which must not become a path. A name with a dot would get no extension.
	private var savedName: String {
		let name = String(session.name.printableLine.map { "<>:\"/\\|?*~".contains($0) ? "-" : $0 }.drop { $0 == "." || $0 == " " })

		return (name.isEmpty ? "Chat" : name) + (savedChat?.type == .rtf ? ".rtf" : ".txt")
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

			Section("Save Chat") {
				Button("Plain Text") { savedChat = SavedChat(type: .plainText, data: Data(chat.transcript.plainText.utf8)) }
				Button("Rich Text (RTF)") { savedChat = SavedChat(type: .rtf, data: chat.transcript.richText(with: model.settings.chatLook)) }
			}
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

/// The search in the text of a chat.
private struct FindBar: View {
	@Bindable var search: TranscriptSearch
	let chat: Chat

	@FocusState private var isFocused: Bool

	private var controller: TranscriptController { chat.transcriptController }

	var body: some View {
		HStack(spacing: 8) {
			TextField("Find…", text: $search.text)
				.textFieldStyle(.roundedBorder)
				.focused($isFocused)
				// What was said last is usually what one looks for, so Return goes back in time.
				.onSubmit { controller.findNext(forward: false) }

			Text(result)
				.foregroundStyle(.secondary)
				.monospacedDigit()
				.lineLimit(1)
				.fixedSize()

			Button("Find Previous", systemImage: "chevron.up") { controller.findNext(forward: false) }
				.labelStyle(.iconOnly)
				.disabled(search.matches.isEmpty)
				.help("Find Previous")
			Button("Find Next", systemImage: "chevron.down") { controller.findNext(forward: true) }
				.labelStyle(.iconOnly)
				.disabled(search.matches.isEmpty)
				.help("Find Next")
			Button("Done", action: controller.endSearch)
		}
		.padding(.horizontal, 12)
		.padding(.vertical, 8)
		.onExitCommand(perform: controller.endSearch)
		.onAppear { isFocused = true }
		.onChange(of: search.focusRequest) { isFocused = true }
		.onChange(of: search.text) {
			search.update(chat.transcript.entries)
			controller.showMatch()
		}
		.onChange(of: chat.transcript.entries.last?.id) { search.update(chat.transcript.entries) }
	}

	private var result: String {
		guard !search.text.isEmpty else { return "" }

		return String(localized: "\((search.position ?? 0).formatted()) of \(search.matches.count.formatted())")
	}
}

/// A chat as a file.
private struct SavedChat: FileDocument {
	static let readableContentTypes = [UTType.plainText, .rtf]

	let type: UTType
	let data: Data

	init(type: UTType, data: Data) {
		self.type = type
		self.data = data
	}

	init(configuration: ReadConfiguration) throws {
		type = configuration.contentType
		data = configuration.file.regularFileContents ?? Data()
	}

	func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
		FileWrapper(regularFileWithContents: data)
	}
}
