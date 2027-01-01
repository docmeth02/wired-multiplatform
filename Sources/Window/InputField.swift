import SwiftUI

/// The counterpart of Views/InputField.swift. It grows with its text.
struct InputField: View {
	/// What the user asks for with a key.
	enum Key {
		case send, sendAction, complete, previous, next
		/// An arrow with the Alt key, which looks for what was sent.
		case previousSent, nextSent
		/// Empties the field, which it does itself if the key is not used.
		case clear
		/// A key that moves through the text above the field.
		case scroll(TranscriptController.Target)
	}

	/// Up and down go through what was sent before, unless the text is so long that it may have lines of its own to go through.
	private static let longestLine = 60

	@Binding var text: FormattedText
	let prompt: String
	/// What the user has to know about the text.
	var note: String?
	/// Whether the text can have formatting.
	var takesFormatting = false
	/// What its lines can be then.
	var lineFormats = Set(LineFormat.allCases)
	var characterLimit = Int.max
	/// The space around the field.
	var insets = EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16)
	/// What the text belongs to, if it is not a new one. The field takes the focus for it, and Escape also ends it without text.
	var editedID: AnyHashable?
	var heights = 36.0...150.0
	/// Whether the Return key sends the text. Otherwise it begins a new line.
	var sendsWithReturn = true
	/// Whether Shift-Return begins a new line, because the server keeps the lines together.
	var takesLines = false
	/// Returns whether the key was used.
	let onKey: (Key) -> Bool

	@State private var formatter = TextFormatter()
	@State private var emoji = EmojiTyping()
	/// The text that up or down has brought back.
	@State private var recalled: String?
	@FocusState private var isFocused: Bool

	@Environment(\.isEnabled) private var isEnabled
	@Environment(\.replacesEmojiNames) private var replacesEmojiNames
	@Environment(\.pictureTarget) private var pictureTarget
	@Environment(FormattingFocus.self) private var formattingFocus: FormattingFocus?

	var body: some View {
		VStack(alignment: .leading, spacing: 5) {
			if !emoji.suggestions.isEmpty {
				SuggestionList(suggestions: emoji.suggestions, chosen: emoji.chosen) { index in
					emoji.take(index, in: formatter)
					isFocused = true
				}
			}

			field

			if let note {
				Label(note, systemImage: "exclamationmark.triangle")
					.font(.callout)
					.foregroundStyle(.secondary)
			}
		}
		.padding(insets)
		.sheet(isPresented: $formatter.isEditingLink) { LinkEditor(formatter: formatter) }
		.onAppear {
			formatter.focus = formattingFocus
			// Only the binding: the field would keep the formatter, and with it itself.
			formatter.didChange = { [text = $text] in text.wrappedValue = $0 }
			update()

			// A page or sheet with a field begins there, as with `focusedOnOpening`.
			isFocused = true
		}
		.onDisappear(perform: formatter.loseFocus)
		.onChange(of: text) {
			if text != formatter.shown {
				formatter.show(text)
				emoji.close()
			}
		}
		.onChange(of: takesFormatting) { update() }
		.onChange(of: lineFormats) { update() }
		.onChange(of: isFocused) {
			if isFocused {
				formatter.takeFocus()
			}
		}
		.onChange(of: editedID) {
			if editedID != nil {
				isFocused = true
			}
		}
	}

	private func update() {
		formatter.characterLimit = characterLimit
		formatter.lineFormats = lineFormats
		formatter.enable(takesFormatting, with: text)

		if formatter.shown != text {
			formatter.show(text)
		}

		if isFocused {
			formatter.takeFocus()
		}
	}

	// MARK: - Editor

	private var field: some View {
		let blocks = formatter.shown.hasBlocks ? formatter.shown.lines.map(BlockLook.init) : []
		let gutter = blocks.compactMap { $0?.indent }.max() ?? 0

		// The invisible text below has the same lines, so that the field gets their height, and the marks of lists their places.
		return lines(blocks, gutter)
			.padding(.horizontal, 9)
			.padding(.vertical, 8)
			.frame(maxWidth: .infinity, minHeight: heights.lowerBound, maxHeight: heights.upperBound, alignment: .topLeading)
			.fixedSize(horizontal: false, vertical: true)
			.clipped()
			.overlay {
				TextEditor(text: Binding { formatter.content } set: { edit($0) }, selection: Binding { formatter.selection } set: { select($0) })
					// Without the frame that the editor has elsewhere.
					.textEditorStyle(.plain)
					.focused($isFocused)
					.onKeyPress(phases: [.down, .repeat], action: receive)
					.accessibilityLabel(prompt)
					.padding(.leading, 4 + gutter)
					.padding(.trailing, 4)
					.padding(.vertical, 8)
			}
			.overlay(alignment: .topLeading) {
				if formatter.shown.isEmpty {
					Text(verbatim: prompt)
						.font(.system(size: TextFormatter.size))
						.foregroundStyle(.tertiary)
						.lineLimit(1)
						.padding(.horizontal, 9)
						.padding(.vertical, 8)
						.allowsHitTesting(false)
						.accessibilityHidden(true)
				}
			}
			.background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 8))
			.overlay {
				RoundedRectangle(cornerRadius: 8)
					.strokeBorder(isFocused ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator))
					.allowsHitTesting(false)
			}
	}

	@ViewBuilder
	private func lines(_ blocks: [BlockLook?], _ gutter: Double) -> some View {
		if blocks.isEmpty {
			// An empty last line counts as well.
			Text(formatter.content + AttributedString(" "))
				.font(.system(size: TextFormatter.size))
				.opacity(0)
				.accessibilityHidden(true)
		} else {
			let parts = formatter.string.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

			VStack(alignment: .leading, spacing: 0) {
				ForEach(parts.indices, id: \.self) { index in
					let look = blocks.indices.contains(index) ? blocks[index] : nil

					HStack(alignment: .firstTextBaseline, spacing: 0) {
						Text(verbatim: look?.mark ?? "")
							.foregroundStyle(.secondary)
							.frame(width: gutter, alignment: .trailing)
							.padding(.trailing, look?.mark == nil ? 0 : 4)
							.frame(width: gutter, alignment: .trailing)
						Text(verbatim: parts[index] + " ")
							.opacity(0)
							.frame(maxWidth: .infinity, alignment: .leading)
					}
					.overlay(alignment: .leading) {
						if look?.barIndent != nil {
							Rectangle()
								.fill(.tertiary)
								.frame(width: 3)
						}
					}
				}
			}
			.font(.system(size: TextFormatter.size))
			.accessibilityHidden(true)
		}
	}

	private func edit(_ text: AttributedString) {
		let old = formatter.string

		formatter.edit(text)
		// The editor tells where the insertion point is after this.
		emoji.changed(from: old, isOn: replacesEmojiNames)
	}

	private func select(_ selection: AttributedTextSelection) {
		formatter.select(selection)
		emoji.moved(in: formatter)
	}

	// MARK: - Keys

	private func receive(_ press: KeyPress) -> KeyPress.Result {
		if emoji.use(press, in: formatter) { return .handled }

		// On Linux, TepUI says that Control is also Command.
		let modifiers = press.modifiers.contains(.control) ? press.modifiers.subtracting(.command) : press.modifiers

		switch press.key {
		case .return where modifiers.isEmpty && sendsWithReturn: _ = onKey(.send)
		case .return where modifiers.isEmpty || modifiers == .shift && (takesLines || !sendsWithReturn): formatter.insertNewline()
		case .return where modifiers == .shift: _ = onKey(.send)
		case .return where modifiers == .option || modifiers == .control:
			if !onKey(.sendAction) {
				formatter.insertNewline()
			}
		case .tab where modifiers.isEmpty: return !text.isEmpty && onKey(.complete) ? .handled : .ignored
		case .escape where !text.isEmpty || editedID != nil:
			if !onKey(.clear) {
				text = FormattedText()
			}
		case .upArrow where modifiers == .option: return onKey(.previousSent) ? .handled : .ignored
		case .downArrow where modifiers == .option: return onKey(.nextSent) ? .handled : .ignored
		case .upArrow where modifiers.isEmpty: return recall(.previous)
		case .downArrow where modifiers.isEmpty: return recall(.next)
		case .pageUp where modifiers.isEmpty: return onKey(.scroll(.pageUp)) ? .handled : .ignored
		case .pageDown where modifiers.isEmpty: return onKey(.scroll(.pageDown)) ? .handled : .ignored
		case .home where modifiers == .control: return onKey(.scroll(.start)) ? .handled : .ignored
		case .end where modifiers == .control: return onKey(.scroll(.end)) ? .handled : .ignored
		case "v" where modifiers == .control: return pastePictures() ? .handled : .ignored
		default: return .ignored
		}

		return .handled
	}

	private func recall(_ key: Key) -> KeyPress.Result {
		let string = text.string

		guard string == recalled || string.count <= Self.longestLine && !string.contains("\n"), onKey(key) else { return .ignored }

		recalled = text.string

		return .handled
	}

	/// Pictures are never a part of the text.
	private func pastePictures() -> Bool {
		guard let pictureTarget else { return false }

		if NSPasteboard.general.hasPictureFiles {
			Task {
				let files = await NSPasteboard.general.pictureFiles()

				pictureTarget.add(files.isEmpty ? NSPasteboard.general.pictures : files)
			}

			return true
		}

		guard case let pictures = NSPasteboard.general.pictures, !pictures.isEmpty else { return false }

		pictureTarget.add(pictures)

		return true
	}
}

/// A field for several lines without formatting in a sheet, which Escape closes.
struct PlainInputField: View {
	@Binding var text: String
	let prompt: String
	let height: Double
	let cancel: () -> Void

	var body: some View {
		InputField(text: Binding { FormattedText(text) } set: { text = $0.string }, prompt: prompt, insets: EdgeInsets(), heights: height...height,
			sendsWithReturn: false) { key in
			guard case .clear = key else { return false }

			cancel()

			return true
		}
	}
}

/// The counterpart of Views/EmojiTyping.swift: replaces the names of emoji that are typed, such as :smile:, and suggests some.
@MainActor @Observable
private final class EmojiTyping {
	private static let maximumCount = 6

	private(set) var suggestions: [EmojiNames.Entry] = []
	private(set) var chosen = 0
	/// The name for which the user has closed the list.
	@ObservationIgnored private var closedLocation: Int?
	/// The text before one character was typed, until the insertion point has moved behind it.
	@ObservationIgnored private var old: String?

	func changed(from old: String, isOn: Bool) {
		self.old = isOn ? old : nil

		if !isOn {
			close()
		}
	}

	/// The insertion point has moved, perhaps because something was typed. The list belongs to the name before it.
	func moved(in formatter: TextFormatter) {
		let old = old

		self.old = nil

		if let old, formatter.string.count == old.count + 1, let end = formatter.insertionPoint, end > 0 {
			if (formatter.string as NSString).character(at: end - 1) == 0x3A {
				closedLocation = nil

				if let (name, range) = name(before: end - 1, in: formatter), let emoji = EmojiNames.all[name] {
					close()

					return formatter.replace(NSRange(location: range.location, length: range.length + 1), with: emoji)
				}
			}

			suggest(in: formatter)
		} else if !suggestions.isEmpty {
			suggest(in: formatter)
		}
	}

	private func name(before end: Int, in formatter: TextFormatter) -> (text: String, range: NSRange)? {
		let text = formatter.string as NSString

		guard let range = EmojiNames.range(in: text, before: end), !formatter.hasLiteralText(in: range) else { return nil }

		return (text.substring(with: NSRange(location: range.location + 1, length: range.length - 1)), range)
	}

	private func suggest(in formatter: TextFormatter) {
		guard let end = formatter.insertionPoint, !EmojiNames.continues(formatter.string as NSString, at: end), let (name, range) = name(before: end, in: formatter),
			name.count > 1, range.location != closedLocation,
			case let suggestions = EmojiNames.all.suggestions(for: name, count: Self.maximumCount), !suggestions.isEmpty else { return close() }

		if suggestions != self.suggestions {
			(self.suggestions, chosen) = (suggestions, 0)
		}
	}

	func close() {
		if !suggestions.isEmpty {
			suggestions = []
		}
	}

	func take(_ index: Int, in formatter: TextFormatter) {
		guard suggestions.indices.contains(index), let end = formatter.insertionPoint, let (_, range) = name(before: end, in: formatter) else { return close() }

		let emoji = suggestions[index].emoji

		close()
		formatter.replace(range, with: emoji)
	}

	/// The keys for the list. Returns whether it has used one.
	func use(_ press: KeyPress, in formatter: TextFormatter) -> Bool {
		guard !suggestions.isEmpty, press.modifiers.isEmpty else { return false }

		switch press.key {
		case .upArrow: chosen = (chosen + suggestions.count - 1) % suggestions.count
		case .downArrow: chosen = (chosen + 1) % suggestions.count
		case .return, .tab: take(chosen, in: formatter)
		case .escape:
			closedLocation = formatter.insertionPoint.flatMap { name(before: $0, in: formatter)?.range.location }
			close()
		default: return false
		}

		return true
	}
}
