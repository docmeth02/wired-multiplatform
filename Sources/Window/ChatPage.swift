import SwiftUI

/// The counterpart of Views/ChatView.swift, whose text is an AppKit view.
struct ChatView: View {
	let model: AppModel
	let session: Session
	@Bindable var chat: Chat

	var body: some View {
		SplitPage(settings: model.settings, pane: .people) {
			VStack(spacing: 0) {
				TranscriptView(transcript: chat.transcript)
				Divider()
				InputField(text: $chat.draft, prompt: prompt, note: chat.refusal) { key in
					guard case .send = key else { return false }

					session.submit(chat.draft, in: chat)

					return true
				}
				.disabled(chat.hasEnded)
			}
		} side: {
			if let person = session.inspectedPerson, chat.contains(person) {
				UserInfoView(model: model, session: session, person: person)
			} else {
				PeopleView(model: model, session: session, chat: chat)
			}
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
			String(localized: "Message to \(chat.names(in: session))")
		}
	}
}

/// The counterpart of Views/InputField.swift.
struct InputField: View {
	enum Key {
		case send
	}

	@Binding var text: String
	let prompt: String
	var note: String?
	/// Returns whether the key was used.
	let onKey: (Key) -> Bool

	var body: some View {
		VStack(alignment: .leading, spacing: 5) {
			TextField(prompt, text: $text)
				.textFieldStyle(.roundedBorder)
				.onSubmit { _ = onKey(.send) }

			if let note {
				Label(note, systemImage: "exclamationmark.triangle")
					.font(.callout)
					.foregroundStyle(.secondary)
			}
		}
		.padding(.horizontal, 16)
		.padding(.vertical, 12)
	}
}

/// The counterpart of Views/TranscriptView.swift.
struct TranscriptView: View {
	let transcript: Transcript

	var body: some View {
		ScrollView {
			LazyVStack(alignment: .leading, spacing: 5) {
				ForEach(transcript.entries) { entry in
					HStack(alignment: .firstTextBaseline, spacing: 8) {
						Text(entry.date, format: .dateTime.hour().minute()).font(.caption).foregroundStyle(.secondary).lineLimit(1).fixedSize()
						Text(Self.text(of: entry)).textSelection(.enabled)
					}
				}
			}
			.padding(12)
			.frame(maxWidth: .infinity, alignment: .leading)
		}
		.defaultScrollAnchor(.bottom)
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
