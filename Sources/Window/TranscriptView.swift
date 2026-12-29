import SwiftUI

/// The counterpart of Views/TranscriptView.swift. Each entry is a view of its own.
struct TranscriptView: View {
	let transcript: Transcript
	let look: ChatLook
	/// The entry above which a line shows how far the user has read.
	var firstUnreadID: Transcript.Entry.ID?
	let controller: TranscriptController

	@State private var position = ScrollPosition(edge: .bottom)

	var body: some View {
		let entries = transcript.entries
		let style = TranscriptStyle(look)

		ScrollView {
			LazyVStack(alignment: .leading, spacing: 0) {
				ForEach(entries) { entry in
					// The numbers of the entries have no gaps.
					let index = entries.startIndex + entry.id - (entries.first?.id ?? 0)

					TranscriptRow(entry: entry, previous: index > entries.startIndex ? entries[index - 1] : nil,
						isFirstUnread: entry.id == firstUnreadID && index > entries.startIndex, style: style.marking(entry, for: controller.search))
				}
			}
			.padding(.horizontal, 20)
			.padding(.vertical, 14)
			.frame(maxWidth: .infinity, alignment: .leading)
		}
		.defaultScrollAnchor(.bottom)
		.scrollPosition($position)
		.onScrollGeometryChange(for: TranscriptController.Metrics.self) { geometry in
			TranscriptController.Metrics(offset: geometry.contentOffset.y, height: geometry.containerSize.height, contentHeight: geometry.contentSize.height)
		} action: { _, new in
			// There is no size before the first layout.
			if new.height > 0 {
				controller.moved(to: new)
			}
		}
		.onAppear {
			if !controller.isAtEnd {
				position.scrollTo(y: controller.metrics.offset)
			}
		}
		.onChange(of: controller.request) { scroll(to: controller.request.target) }
		.background(style.backgroundColor)
		.accessibilityLabel("Chat")
	}

	private func scroll(to target: TranscriptController.Target) {
		let metrics = controller.metrics
		// A line of the old page stays visible.
		let page = max(metrics.height - 40, 40)

		switch target {
		case .start: position.scrollTo(edge: .top)
		case .end: position.scrollTo(edge: .bottom)
		case .pageUp: position.scrollTo(y: max(metrics.offset - page, 0))
		case .pageDown: position.scrollTo(y: min(metrics.offset + page, max(metrics.contentHeight - metrics.height, 0)))
		case .entry(let id): position.scrollTo(id: id, anchor: .center)
		}
	}
}

/// What decides how a chat looks.
struct ChatLook: Equatable {
	var appearance = ChatAppearance()
	var options = ChatOptions()
}

extension Settings {
	var chatLook: ChatLook {
		ChatLook(appearance: chatAppearance, options: chatOptions)
	}
}

private struct TranscriptRow: View {
	let entry: Transcript.Entry
	let previous: Transcript.Entry?
	let isFirstUnread: Bool
	let style: TranscriptStyle

	var body: some View {
		let pause = previous.flatMap { style.pauseDescription(from: $0.date, to: entry.date) }
		let isContinued = pause == nil && previous.map { style.continues($0, with: entry) } ?? false

		VStack(alignment: .leading, spacing: 0) {
			if isFirstUnread {
				Rectangle()
					.fill(.tint)
					.frame(height: 1)
					.padding(.top, 6)
			}

			if let pause {
				note(Text(pause))
					.padding(.top, style.isCompact ? 8 : 20)
			}

			content(isContinued: isContinued)
				// Longer lines are hard to read.
				.frame(maxWidth: style.isCompact ? .infinity : TranscriptStyle.maximumWidth, alignment: .leading)
		}
		.frame(maxWidth: .infinity, alignment: .leading)
		.contextMenu {
			Button("Copy") {
				NSPasteboard.general.clearContents()
				NSPasteboard.general.setString(entry.plainText, forType: .string)
			}

			LinkActions(text: entry.plainText)
		}
	}

	@ViewBuilder
	private func content(isContinued: Bool) -> some View {
		switch entry.content {
		case .said(let text, let nick) where style.isCompact:
			line(style.time(of: entry) + style.name(nick, followedBy: ": ") + style.linked(text))
				.padding(.top, 3)

		case .said(let text, let nick):
			HStack(alignment: .top, spacing: 12) {
				if isContinued {
					Color.clear
						.frame(width: TranscriptStyle.avatarSize, height: 1)
				} else {
					AvatarView(nick: nick, icon: entry.person?.icon, size: TranscriptStyle.avatarSize)
						.padding(.top, 3)
				}

				VStack(alignment: .leading, spacing: 2) {
					if !isContinued {
						HStack(alignment: .firstTextBaseline, spacing: 8) {
							Text(style.name(nick))
								.lineLimit(1)
							Text(entry.date.timeDescription)
								.font(style.smallFont)
								.foregroundStyle(style.secondaryColor)
								.lineLimit(1)
								.fixedSize()
						}
					}

					line(style.linked(text))
				}
			}
			.padding(.top, isContinued ? 2 : 14)

		case .action(let text, let nick):
			line(style.time(of: entry) + style.name(nick, followedBy: " ") + style.linked(text, isAction: true))
				.padding(.leading, style.isCompact ? 0 : TranscriptStyle.avatarSize + 12)
				.padding(.top, style.isCompact ? 3 : 14)

		case .event(let text) where style.isCompact:
			line(style.time(of: entry) + style.small(text))
				.padding(.top, 3)

		case .event(let text):
			note(Text(style.small(text)))
				.padding(.top, isContinued ? 1 : 12)
		}
	}

	private func line(_ text: AttributedString) -> some View {
		Text(text)
			.lineSpacing(style.lineSpacing)
			.textSelection(.enabled)
			.frame(maxWidth: .infinity, alignment: .leading)
	}

	private func note(_ text: Text) -> some View {
		text
			.font(style.smallFont)
			.foregroundStyle(style.secondaryColor)
			.multilineTextAlignment(style.isCompact ? .leading : .center)
			.textSelection(.enabled)
			.frame(maxWidth: .infinity, alignment: style.isCompact ? .leading : .center)
	}
}

/// Turns what happens in a chat into text with the look that the user has chosen, as in Views/TranscriptView.swift.
@MainActor
private struct TranscriptStyle {
	static let avatarSize = 32.0
	static let maximumWidth = 760.0
	/// After this time, somebody who goes on speaking is named again.
	private static let groupDuration: TimeInterval = 5 * 60

	let isCompact: Bool
	let smallFont: Font
	let color: Color
	let secondaryColor: Color
	let backgroundColor: Color
	let lineSpacing: Double
	private let options: ChatOptions
	private let font: Font
	/// Whether the user has chosen colors, which nicks must not disturb.
	private let hasOwnColors: Bool
	/// What the user searches for, if the entry has it.
	private var mark: (text: String, color: Color)?

	init(_ look: ChatLook) {
		let appearance = look.appearance
		let size = appearance.textSize
		let smallSize = max(size - (appearance.isCompact ? 2 : 3), 9)
		// A color that fits only one appearance needs a partner that doesn't change either.
		let ownColor = (appearance.textColor ?? appearance.backgroundColor?.opposite).map(Color.init)

		isCompact = appearance.isCompact
		options = look.options
		font = appearance.fontName.map { .custom($0, size: size) } ?? .system(size: size)
		smallFont = appearance.fontName.map { .custom($0, size: smallSize) } ?? .system(size: smallSize)
		color = ownColor ?? .primary
		secondaryColor = ownColor?.opacity(0.7) ?? .secondary
		hasOwnColors = ownColor != nil
		backgroundColor = (appearance.backgroundColor ?? appearance.textColor?.opposite).map(Color.init) ?? Color(nsColor: .textBackgroundColor)
		lineSpacing = isCompact ? 2 : (size * 0.2).rounded()
	}

	/// The same with what was found in the entry marked, and more so in the one that the search is at.
	func marking(_ entry: Transcript.Entry, for search: TranscriptSearch?) -> Self {
		guard let search, !search.text.isEmpty else { return self }

		var style = self

		style.mark = (search.text, entry.id == search.current ? .orange.opacity(0.7) : .yellow.opacity(0.35))

		return style
	}

	private func marked(_ text: AttributedString) -> AttributedString {
		guard let mark else { return text }

		var result = text

		for range in TranscriptSearch.ranges(of: mark.text, in: String(text.characters)).compactMap({ Range($0, in: text) }) {
			result[range].backgroundColor = mark.color
		}

		return result
	}

	/// The time, if the user wants to see it after such a pause, or the day when a new one has begun. It must stay true, so
	/// it is never "today".
	func pauseDescription(from start: Date, to end: Date) -> String? {
		if !Calendar.current.isDate(start, inSameDayAs: end) {
			return "\(end.formatted(.dateTime.weekday(.wide).day().month(.wide))), \(end.timeDescription)"
		}

		guard let minutes = options.pauseMinutes, end.timeIntervalSince(start) >= Double(minutes) * 60 else { return nil }

		return end.timeDescription
	}

	/// Whether the same user goes on speaking, so that the nick needs no repetition, or more happens without anyone speaking.
	func continues(_ previous: Transcript.Entry, with entry: Transcript.Entry) -> Bool {
		if case .event = previous.content, case .event = entry.content { return true }

		guard case .said(_, let previousNick) = previous.content, case .said(_, let nick) = entry.content else { return false }

		return previousNick == nick && previous.person === entry.person && entry.date.timeIntervalSince(previous.date) < Self.groupDuration
	}

	/// The time before a line of a compact chat.
	func time(of entry: Transcript.Entry) -> AttributedString {
		guard isCompact, options.showsTimes else { return AttributedString() }

		var style = self

		style.mark = nil // the search doesn't look at the times

		return style.small(entry.date.timeDescription + "  ")
	}

	func name(_ nick: String, followedBy separator: String = "") -> AttributedString {
		var result = AttributedString(nick + separator)

		result.font = font.weight(.semibold)
		result.foregroundColor = hasOwnColors ? color : Color(nsColor: Avatar.textColor(of: nick))

		return marked(result)
	}

	func small(_ text: String) -> AttributedString {
		var result = AttributedString(text)

		result.font = smallFont
		result.foregroundColor = secondaryColor

		return marked(result)
	}

	/// The text of a user with links, highlights and perhaps smileys.
	func linked(_ text: String, isAction: Bool = false) -> AttributedString {
		let text = options.showsSmileys ? Smileys.replace(in: text) : text
		var result = AttributedString(text)

		result.font = isAction ? font.italic() : font
		result.foregroundColor = isAction ? secondaryColor : color

		func range(_ range: Range<String.Index>) -> Range<AttributedString.Index>? {
			Range(range, in: result)
		}

		for highlight in options.highlights {
			for range in highlight.ranges(in: text).compactMap(range) {
				result[range].foregroundColor = Color(highlight.color)
			}
		}

		for link in TextLink.all(in: text) {
			guard let range = range(link.range) else { continue }

			result[range].link = link.url
			result[range].underlineStyle = .single

			if hasOwnColors {
				result[range].foregroundColor = color
			}
		}

		return marked(result)
	}
}

private extension ChatAppearance.Color {
	/// Black or white, whichever has more contrast to this color.
	var opposite: Self {
		func light(_ value: Double) -> Double {
			value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
		}

		let luminance = 0.2126 * light(red) + 0.7152 * light(green) + 0.0722 * light(blue)
		let value = luminance > 0.179 ? 0.0 : 1.0

		return Self(red: value, green: value, blue: value)
	}
}

extension NSColor {
	convenience init(_ color: ChatAppearance.Color) {
		self.init(srgbRed: color.red, green: color.green, blue: color.blue, alpha: 1)
	}
}

extension Color {
	init(_ color: ChatAppearance.Color) {
		self.init(.sRGB, red: color.red, green: color.green, blue: color.blue)
	}
}
