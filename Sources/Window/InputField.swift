import SwiftUI

/// The counterpart of Views/InputField.swift. It grows with its text.
struct InputField: View {
	/// What the user asks for with a key.
	enum Key {
		case send, sendAction, complete, previous, next
		/// Empties the field, which it does itself if the key is not used.
		case clear
		/// A key that moves through the text above the field.
		case scroll(TranscriptController.Target)
	}

	/// Up and down go through what was sent before, unless the text is so long that it may have lines of its own to go through.
	private static let longestLine = 60

	@Binding var text: String
	let prompt: String
	/// What the user has to know about the text.
	var note: String?
	var characterLimit = Int.max
	/// Returns whether the key was used.
	let onKey: (Key) -> Bool

	/// The text that up or down has brought back.
	@State private var recalled: String?

	var body: some View {
		VStack(alignment: .leading, spacing: 5) {
			TextField(prompt, text: limitedText, axis: .vertical)
				.textFieldStyle(.roundedBorder)
				.lineLimit(1...6)
				.onKeyPress(phases: [.down, .repeat], action: receive)
				.focusedOnOpening()
				.accessibilityLabel(prompt)

			if let note {
				Label(note, systemImage: "exclamationmark.triangle")
					.font(.callout)
					.foregroundStyle(.secondary)
			}
		}
		.padding(.horizontal, 16)
		.padding(.vertical, 12)
	}

	private var limitedText: Binding<String> {
		Binding { text } set: { text = $0.count > characterLimit ? String($0.prefix(characterLimit)) : $0 }
	}

	private func receive(_ press: KeyPress) -> KeyPress.Result {
		switch press.key {
		// With Shift the field begins a new line.
		case .return where press.modifiers.isEmpty: _ = onKey(.send)
		case .return where press.modifiers == .option || press.modifiers == .control: _ = onKey(.sendAction)
		case .tab where press.modifiers.isEmpty: return !text.isEmpty && onKey(.complete) ? .handled : .ignored
		case .escape where !text.isEmpty:
			if !onKey(.clear) {
				text = ""
			}
		case .upArrow where press.modifiers.isEmpty: return recall(.previous)
		case .downArrow where press.modifiers.isEmpty: return recall(.next)
		case .pageUp where press.modifiers.isEmpty: return onKey(.scroll(.pageUp)) ? .handled : .ignored
		case .pageDown where press.modifiers.isEmpty: return onKey(.scroll(.pageDown)) ? .handled : .ignored
		case .home where press.modifiers == .control: return onKey(.scroll(.start)) ? .handled : .ignored
		case .end where press.modifiers == .control: return onKey(.scroll(.end)) ? .handled : .ignored
		default: return .ignored
		}

		return .handled
	}

	private func recall(_ key: Key) -> KeyPress.Result {
		guard text == recalled || text.count <= Self.longestLine && !text.contains("\n"), onKey(key) else { return .ignored }

		recalled = text

		return .handled
	}
}
