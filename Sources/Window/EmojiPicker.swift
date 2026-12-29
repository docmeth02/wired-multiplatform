import SwiftUI

/// See Views/ReactionPopover.swift.
enum ReactionPopover {
	/// How long the pointer has to rest on a reaction until its names are shown.
	static let delay = Duration.milliseconds(600)
}

/// The counterpart of the one in Views/ReactionPopover.swift. No picker of a system tells here what was chosen, so this has its own.
@MainActor @Observable
final class EmojiCatcher {
	static let shared = EmojiCatcher()

	/// What gets the emoji, as long as the picker is open.
	fileprivate var receive: ((String) -> Void)?

	static func pick(in view: NSView, at place: NSRect, receive: @escaping (String) -> Void) {
		shared.receive = receive
	}
}

/// Shows the picker for whatever asks for an emoji.
struct EmojiPicking: ViewModifier {
	private let catcher = EmojiCatcher.shared

	func body(content: Content) -> some View {
		content.sheet(isPresented: Binding { catcher.receive != nil } set: { if !$0 { catcher.receive = nil } }) {
			VStack(spacing: 0) {
				EmojiPicker { emoji in
					catcher.receive?(emoji)
					catcher.receive = nil
				}

				Divider()

				HStack {
					Spacer()
					Button("Cancel", role: .cancel) { catcher.receive = nil }
						.keyboardShortcut(.cancelAction)
				}
				.padding(12)
			}
		}
	}
}

/// All emoji, and a field to look for one by its English name.
struct EmojiPicker: View {
	let choose: (String) -> Void

	private static let columns = 9
	private static let side = 34.0
	private static let all: [String] = EmojiTable.text.split(separator: "\n").compactMap { $0.split(separator: " ").first.map(String.init) }

	@State private var text = ""
	@FocusState private var isFocused: Bool

	var body: some View {
		let emoji = text.isEmpty ? Self.all : EmojiNames.all.suggestions(for: text, count: 90).map(\.emoji)

		VStack(spacing: 8) {
			TextField("Search", text: $text)
				.textFieldStyle(.roundedBorder)
				.focused($isFocused)
				.onSubmit {
					if !text.isEmpty, let first = emoji.first {
						choose(first)
					}
				}

			ScrollView {
				LazyVStack(spacing: 0) {
					ForEach(Array(stride(from: 0, to: emoji.count, by: Self.columns)), id: \.self) { start in
						HStack(spacing: 0) {
							ForEach(emoji[start..<min(start + Self.columns, emoji.count)], id: \.self, content: button)
							Spacer(minLength: 0)
						}
					}
				}
			}
			.frame(width: Self.side * Double(Self.columns) + 16, height: 260)
		}
		.padding(12)
		.fixedSize(horizontal: true, vertical: false)
		.onAppear { isFocused = true }
	}

	private func button(_ emoji: String) -> some View {
		Button { choose(emoji) } label: {
			Text(verbatim: emoji)
				.font(.system(size: 20))
				.frame(width: Self.side, height: Self.side)
				.contentShape(.rect)
		}
		.buttonStyle(.plain)
	}
}
