import SwiftUI

/// The counterpart of Views/TranscriptView.swift. Each entry is a view of its own.
struct TranscriptView: View {
	let transcript: Transcript
	let look: ChatLook
	/// The entry above which a line shows how far the user has read.
	var firstUnreadID: Transcript.Entry.ID?
	/// What can be done with an entry, for its menu.
	var actions: (Transcript.Entry.ID) -> [TranscriptAction] = { _ in [] }
	var reactions: TranscriptReactions?
	var pictures: TranscriptPictures?
	/// The picture of a user as it is now.
	var icon: (Person) -> Icon? = { $0.icon }
	/// Changes with what `icon` returns.
	var iconRevision = 0
	let controller: TranscriptController

	var body: some View {
		VStack(spacing: 0) {
			if let search = controller.search {
				FindBar(search: search, transcript: transcript, controller: controller)
				Divider()
			}

			TranscriptScrollView(transcript: transcript, firstUnreadID: firstUnreadID, style: TranscriptStyle(look), actions: actions, reactions: reactions,
				pictures: pictures, icon: icon, iconRevision: iconRevision, controller: controller)
				// Another chat has a position of its own.
				.id(ObjectIdentifier(controller))
		}
	}
}

/// Something that can be done with an entry.
struct TranscriptAction {
	var title: String
	var symbol: String?
	var isOn = false
	/// What the menu offers instead.
	var children: [TranscriptAction] = []
	var perform: @MainActor () -> Void
}

/// What users can do with the reactions of a chat.
struct TranscriptReactions {
	var canReact: (Transcript.Entry.ID) -> Bool
	/// Gives an emoji to an entry, or takes it back.
	var react: (String, Transcript.Entry.ID) -> Void
	/// Makes the view for the reactions to an entry. The last argument closes it.
	var panel: (Transcript.Entry.ID, _ isHint: Bool, @escaping (_ wantsMore: Bool) -> Void) -> AnyView
}

/// What the chat shows for the pictures of its lines.
struct TranscriptPictures {
	/// Makes the view of a picture, which belongs to a stored entry or to none. The last argument is called when its dimensions change.
	var view: (Picture, EntryID?, _ didTurn: @escaping () -> Void) -> AnyView
	/// As it is seen.
	var dimensions: (Picture, EntryID?) -> PictureDimensions
	/// The first one is that of a click.
	var actions: (Picture, EntryID?) -> [TranscriptAction]
	var state: (Picture, EntryID?) -> String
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

private struct TranscriptScrollView: View {
	let transcript: Transcript
	let firstUnreadID: Transcript.Entry.ID?
	let style: TranscriptStyle
	let actions: (Transcript.Entry.ID) -> [TranscriptAction]
	let reactions: TranscriptReactions?
	let pictures: TranscriptPictures?
	let icon: (Person) -> Icon?
	let iconRevision: Int
	let controller: TranscriptController

	/// How much is visible above the entry where the user begins.
	private static let openingMargin = 60.0
	private static let openingAttempts = 10

	@State private var position = ScrollPosition(edge: .bottom)
	@State private var hasSize = false
	@State private var opening: Task<Void, Never>?

	var body: some View {
		let entries = transcript.entries

		ScrollView {
			LazyVStack(alignment: .leading, spacing: 0) {
				ForEach(Array(zip(entries.indices, entries)), id: \.1.id) { index, entry in
					TranscriptRow(entry: entry, previous: index > entries.startIndex ? entries[index - 1] : nil,
						isFirstUnread: entry.id == firstUnreadID && index > entries.startIndex, isRevealed: entry.id == controller.revealedID,
						style: style.marking(entry, for: controller.search), actions: actions, reactions: reactions, pictures: pictures,
						icon: entry.person.flatMap(icon), controller: controller)
				}
			}
			.scrollTargetLayout()
			.padding(.horizontal, 20)
			.padding(.vertical, 14)
			.frame(maxWidth: .infinity, alignment: .leading)
		}
		.defaultScrollAnchor(.bottom)
		.scrollPosition(requestedPosition)
		.onScrollGeometryChange(for: TranscriptController.Metrics.self) { geometry in
			TranscriptController.Metrics(offset: geometry.contentOffset.y, height: geometry.containerSize.height, contentHeight: geometry.contentSize.height)
		} action: { _, new in
			// There is no size before the first layout. Not every system tells of that.
			guard new.height > 0 else { return }

			let isFirst = !hasSize

			hasSize = true
			controller.moved(to: new)

			if isFirst, let id = controller.openingID {
				scroll(to: .opening(id))
			}
		}
		.onScrollTargetVisibilityChange(idType: Transcript.Entry.ID.self, threshold: 0.01) { controller.moved(to: $0) }
		.onAppear {
			controller.entries = entries

			if let id = controller.openingID {
				scroll(to: .opening(id))
			} else if !controller.isAtEnd {
				position.scrollTo(y: controller.metrics.offset)
			}
		}
		.onDisappear {
			opening?.cancel()
			controller.entries = nil
		}
		.onChange(of: transcript.revision) { controller.entries = entries }
		.onChange(of: entries.last?.id) { controller.entries = entries }
		.onChange(of: controller.request) { scroll(to: controller.request.target) }
		.background(style.backgroundColor)
		.accessibilityLabel("Chat")
	}

	/// Without where the user scrolls to, as that would make all of the text again with each line that goes by.
	private var requestedPosition: Binding<ScrollPosition> {
		Binding { position } set: { new in
			if !new.isPositionedByUser {
				position = new
			}
		}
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
		case .entry(let id): position.scrollTo(id: id, anchor: UnitPoint(x: 0.5, y: 1.0 / 3))
		case .opening(let id):
			guard metrics.height > 0 else { return }

			opening?.cancel()
			opening = Task { await open(at: id) }
		}
	}

	/// Goes to where the user begins to read, again if the lines only get their size afterwards. Until it is there, nothing
	/// counts as read: the view still tells of its old place, which often is the end.
	private func open(at id: Transcript.Entry.ID) async {
		for _ in 0..<Self.openingAttempts where transcript.entries.contains(where: { $0.id == id }) {
			guard !Task.isCancelled, controller.openingID == id else { return }

			let old = controller.metrics

			position.scrollTo(id: id, anchor: UnitPoint(x: 0.5, y: min(Self.openingMargin / old.height, 0.5)))
			try? await Task.sleep(for: .milliseconds(150))

			let new = controller.metrics

			// The offset may change: that can be the user already.
			if new.height == old.height, new.contentHeight == old.contentHeight, controller.visibleIDs.contains(id) { break }
		}

		guard !Task.isCancelled, controller.openingID == id else { return }

		controller.opened()
		controller.moved(to: controller.metrics)
	}
}

private struct TranscriptRow: View {
	let entry: Transcript.Entry
	let previous: Transcript.Entry?
	let isFirstUnread: Bool
	let isRevealed: Bool
	let style: TranscriptStyle
	let actions: (Transcript.Entry.ID) -> [TranscriptAction]
	let reactions: TranscriptReactions?
	let pictures: TranscriptPictures?
	let icon: Icon?
	let controller: TranscriptController

	@Environment(\.openURL) private var openURL
	@Environment(LinkOpener.self) private var opener: LinkOpener?

	var body: some View {
		let pause = style.pauseDescription(before: entry, after: previous)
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
		.background(isRevealed ? AnyShapeStyle(.tint.opacity(0.15)) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 6))
		.contextMenu { menu }
		.popover(isPresented: isPanelShown, arrowEdge: .bottom) { panel }
		.environment(\.openURL, OpenURLAction { url in
			open(url)

			return .handled
		})
		.task(id: isRevealed) {
			if isRevealed, (try? await Task.sleep(for: .seconds(2))) != nil {
				controller.endRevealing(entry.id)
			}
		}
	}

	// MARK: - Content

	@ViewBuilder
	private func content(isContinued: Bool) -> some View {
		switch entry.content {
		case .said(let text, let nick) where style.isCompact:
			VStack(alignment: .leading, spacing: 2) {
				quote
				words(text, after: style.time(of: entry) + style.name(nick, followedBy: ": "))
				additions
			}
			.padding(.top, 3)

		case .said(let text, let nick):
			HStack(alignment: .top, spacing: 12) {
				if isContinued {
					Color.clear
						.frame(width: TranscriptStyle.avatarSize, height: 1)
				} else {
					AvatarView(nick: nick, icon: icon, size: TranscriptStyle.avatarSize)
						.padding(.top, 3)
				}

				VStack(alignment: .leading, spacing: 2) {
					if !isContinued {
						HStack(alignment: .firstTextBaseline, spacing: 8) {
							Text(style.name(nick))
								.lineLimit(1)
								.help(description(of: entry.person))
							Text(entry.date.timeDescription)
								.font(style.smallFont)
								.foregroundStyle(style.secondaryColor)
								.lineLimit(1)
								.fixedSize()
						}
					}

					quote
					words(text)
					additions
				}
			}
			.padding(.top, isContinued ? 2 : 14)

		case .action(let text, let nick):
			VStack(alignment: .leading, spacing: 2) {
				quote
				words(text, after: style.time(of: entry) + style.name(nick, followedBy: " "), isAction: true)
				additions
			}
			.padding(.leading, style.isCompact ? 0 : TranscriptStyle.avatarSize + 12)
			.padding(.top, style.isCompact ? 3 : 14)

		case .event(let text) where style.isCompact:
			line(style.time(of: entry) + style.note(text))
				.padding(.top, 3)

		case .event(let text):
			note(Text(style.note(text)))
				.padding(.top, isContinued ? 1 : 12)
		}
	}

	/// If the server tells whether the user is a member, the pointer shows that and the login.
	private func description(of person: Person?) -> String {
		guard let person, let kind = person.kindDescription else { return "" }

		return person.isMember == true ? "\(kind) · \(person.login)" : kind
	}

	/// The words of the entry. Quotations and lists don't begin beside the nick.
	@ViewBuilder
	private func words(_ text: FormattedText, after start: AttributedString = AttributedString(), isAction: Bool = false) -> some View {
		let text = text.withoutExtraLines
		let mark = entry.isEdited ? style.small(" \(Transcript.Item.editedMark)") : AttributedString()

		if text.hasBlocks {
			let sections = text.sections
			let isBlockFirst = sections.first?.look != nil

			VStack(alignment: .leading, spacing: 3) {
				if isBlockFirst, !start.characters.isEmpty {
					line(start)
				}

				ForEach(sections.indices, id: \.self) { index in
					let isLast = index == sections.count - 1
					let words = style.words(sections[index].text, isAction: isAction, isFixedWidth: sections[index].look?.isFixedWidth == true)

					section((index == 0 && !isBlockFirst ? start : AttributedString()) + words + (isLast ? mark : AttributedString()), sections[index].look)
				}
			}
		} else if !text.isEmpty || !start.characters.isEmpty || !mark.characters.isEmpty {
			line(start + style.words(text, isAction: isAction) + mark)
		}
	}

	@ViewBuilder
	private func section(_ text: AttributedString, _ look: BlockLook?) -> some View {
		HStack(alignment: .firstTextBaseline, spacing: 0) {
			if let look, look.indent > 0, !look.isFixedWidth {
				Text(verbatim: look.mark ?? "")
					.font(style.font)
					.foregroundStyle(style.secondaryColor)
					.padding(.leading, max(look.markIndent, 0))
					.frame(width: look.indent, alignment: .leading)
			}

			if look?.isFixedWidth == true {
				line(text)
					.padding(6)
					.background(style.color.opacity(0.06), in: .rect(cornerRadius: 5))
			} else {
				line(text)
			}
		}
		.overlay(alignment: .leading) {
			if let barIndent = look?.barIndent {
				Rectangle()
					.fill(style.color.opacity(0.3))
					.frame(width: 3)
					.padding(.leading, barIndent)
			}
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

	/// What the entry answers, in one line. An own one has the color for what is important.
	@ViewBuilder
	private var quote: some View {
		if let quote = entry.quote {
			Button { controller.openQuote(of: entry.id) } label: {
				Text(verbatim: "\u{21A9}\u{FE0E} \(quote.shownText)")
					.font(style.smallFont)
					.foregroundStyle(quote.isOwn && !style.hasOwnColors ? AnyShapeStyle(.tint) : AnyShapeStyle(style.secondaryColor))
					.lineLimit(1)
					.contentShape(.rect)
			}
			.buttonStyle(.plain)
			.disabled(!quote.canBeShown)
			.help(quote.canBeShown ? String(localized: "Show the line that this one answers") : "")
			.padding(.top, style.isCompact ? 2 : 4)
		}
	}

	// MARK: - Pictures and reactions

	@ViewBuilder
	private var additions: some View {
		if let pictures, !entry.pictures.isEmpty {
			FlowLayout(spacing: 6) {
				ForEach(entry.pictures.indices, id: \.self) { index in
					PlacedPicture(picture: entry.pictures[index], entry: entry.number, pictures: pictures)
				}
			}
			.padding(.top, 4)
		}

		if let reactions, !entry.reactions.isEmpty {
			FlowLayout(spacing: 5) {
				ForEach(entry.reactions, id: \.emoji) { chip($0, reactions) }
			}
			.padding(.top, 4)
			.padding(.bottom, 2)
		}
	}

	private func chip(_ reaction: Reaction, _ reactions: TranscriptReactions) -> some View {
		Button {
			if reactions.canReact(entry.id) {
				reactions.react(reaction.emoji, entry.id)
			} else {
				controller.showReactions(to: entry.id)
			}
		} label: {
			HStack(spacing: 5) {
				Text(reaction.emoji)
				Text(reaction.count.formatted())
					.monospacedDigit()
					.foregroundStyle(reaction.isOwn ? AnyShapeStyle(.tint) : AnyShapeStyle(style.secondaryColor))
			}
			.font(style.smallFont)
			.padding(.horizontal, 8)
			.padding(.vertical, 2)
			.background(reaction.isOwn ? AnyShapeStyle(.tint.opacity(0.16)) : AnyShapeStyle(style.color.opacity(0.07)), in: .capsule)
			.contentShape(.capsule)
		}
		.buttonStyle(.plain)
		.accessibilityLabel(reaction.label)
		.accessibilityAddTraits(reaction.isOwn ? .isSelected : [])
	}

	private var isPanelShown: Binding<Bool> {
		Binding { controller.panel?.entryID == entry.id } set: { isShown in
			if !isShown, controller.panel?.entryID == entry.id {
				controller.panel = nil
			}
		}
	}

	@ViewBuilder
	private var panel: some View {
		if let reactions, let panel = controller.panel {
			if panel.isPicker {
				EmojiPicker { emoji in
					controller.panel = nil
					reactions.react(emoji, entry.id)
				}
			} else {
				reactions.panel(entry.id, false) { wantsMore in
					controller.panel = wantsMore ? TranscriptController.Panel(entryID: entry.id, isPicker: true) : nil
				}
			}
		}
	}

	// MARK: - Menu

	@ViewBuilder
	private var menu: some View {
		let actions = actions(entry.id)

		ForEach(actions.indices, id: \.self) { TranscriptActionItem(action: actions[$0]) }

		if let pictures, !entry.pictures.isEmpty {
			ForEach(entry.pictures.indices, id: \.self) { index in
				let actions = pictures.actions(entry.pictures[index], entry.number)

				Section(entry.pictures.count > 1 ? entry.pictures[index].name : "") {
					ForEach(actions.indices, id: \.self) { TranscriptActionItem(action: actions[$0]) }
				}
			}
		}

		Section {
			Button("Copy") {
				NSPasteboard.general.clearContents()
				NSPasteboard.general.setString(entry.plainText, forType: .string)
			}

			LinkActions(text: entry.content.text)
		}
	}

	private func open(_ url: URL) {
		let text = entry.content.text
		let links = text.links.filter { $0.address != nil && $0.url == url }

		// Only the address is known, so that the text that says the least about it counts.
		if let opener, let link = links.first(where: { $0.address?.isShown(by: $0.text) == false }) ?? links.first, let address = link.address {
			opener.open(address, text: link.text, with: openURL)
		} else {
			openURL(url)
		}
	}
}

/// A picture with the size that it will have.
private struct PlacedPicture: View {
	let picture: Picture
	let entry: EntryID?
	let pictures: TranscriptPictures

	/// Changes when it becomes known that the picture has to be turned.
	@State private var turns = 0

	var body: some View {
		let size = turns >= 0 ? PictureView.size(of: pictures.dimensions(picture, entry)) : .zero

		pictures.view(picture, entry) { turns += 1 }
			.frame(width: size.width, height: size.height)
	}
}

/// An action in a menu, with others below it if there are some.
struct TranscriptActionItem: View {
	let action: TranscriptAction

	var body: some View {
		if !action.children.isEmpty {
			Menu(action.title) {
				ForEach(action.children.indices, id: \.self) { index in
					let child = action.children[index]

					if child.isOn {
						Toggle(child.title, isOn: Binding { true } set: { _ in child.perform() })
					} else {
						Button(child.title, action: child.perform)
					}
				}
			}
		} else {
			Button(action.title, action: action.perform)
		}
	}
}

/// The search in the text of a chat.
private struct FindBar: View {
	@Bindable var search: TranscriptSearch
	let transcript: Transcript
	let controller: TranscriptController

	@FocusState private var isFocused: Bool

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
			search.update(transcript.entries)
			controller.showMatch()
		}
		.onChange(of: transcript.entries.last?.id) { search.update(transcript.entries) }
		.onChange(of: transcript.revision) { search.update(transcript.entries) }
	}

	private var result: String {
		guard !search.text.isEmpty else { return "" }

		return String(localized: "\((search.position ?? 0).formatted()) of \(search.matches.count.formatted())")
	}
}

private extension Transcript.Quote {
	var isOwn: Bool {
		if case .text(_, _, isOwn: true) = self { true } else { false }
	}

	var shownText: String {
		switch self {
		case .text(let words, let nick, _): nick.map { "\($0): \(words)" } ?? words
		case .deleted: String(localized: "Answers a line that was deleted")
		case .notLoaded: String(localized: "Answers an older line")
		case .missing: String(localized: "Answers a line that is not available")
		}
	}
}

private extension FormattedText {
	/// With only one of several empty lines, because many of them would separate the lines of a message like those of different users.
	var withoutExtraLines: Self {
		var kept: [Range<Int>] = []
		var isAfterEmptyLine = false

		for line in lines {
			let isEmpty = self[line.range].string.unicodeScalars.allSatisfy {
				// The braille pattern without dots is no space for Unicode.
				$0.properties.isWhitespace || $0.properties.isDefaultIgnorableCodePoint || $0 == "\u{2800}"
			} && !line.isFirstOfItem

			if !(isEmpty && isAfterEmptyLine) {
				let end = min(line.range.upperBound + 1, string.utf8.count)

				if let last = kept.last, last.upperBound == line.range.lowerBound {
					kept[kept.count - 1] = last.lowerBound..<end
				} else {
					kept.append(line.range.lowerBound..<end)
				}
			}

			isAfterEmptyLine = isEmpty
		}

		return kept == [0..<string.utf8.count] ? self : kept.map { self[$0] }.reduce(Self(), +)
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
	let font: Font
	let smallFont: Font
	let color: Color
	let secondaryColor: Color
	let backgroundColor: Color
	let lineSpacing: Double
	/// Whether the user has chosen colors, which nicks must not disturb.
	let hasOwnColors: Bool
	private let options: ChatOptions
	private let codeFont: Font
	/// The colors in the text have to be readable on this one.
	private let background: NSColor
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
		codeFont = .system(size: max(size - 1, 9), design: .monospaced)
		color = ownColor ?? .primary
		secondaryColor = ownColor?.opacity(0.7) ?? .secondary
		hasOwnColors = ownColor != nil
		background = (appearance.backgroundColor ?? appearance.textColor?.opposite).map(NSColor.init) ?? .textBackgroundColor
		backgroundColor = Color(nsColor: background)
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
	func pauseDescription(before entry: Transcript.Entry, after previous: Transcript.Entry?) -> String? {
		guard let previous else {
			// What was stored on another day would look as if it was from today.
			return entry.number != nil && !Calendar.current.isDateInToday(entry.date) ? dayDescription(entry.date) : nil
		}

		if !Calendar.current.isDate(previous.date, inSameDayAs: entry.date) {
			return dayDescription(entry.date)
		}

		guard let minutes = options.pauseMinutes, entry.date.timeIntervalSince(previous.date) >= Double(minutes) * 60 else { return nil }

		return entry.date.timeDescription
	}

	private func dayDescription(_ date: Date) -> String {
		"\(date.formatted(.dateTime.weekday(.wide).day().month(.wide))), \(date.timeDescription)"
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

		return unmarked.small(entry.date.timeDescription + "  ")
	}

	/// The search doesn't look at everything.
	private var unmarked: Self {
		var style = self

		style.mark = nil

		return style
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

	/// What happens without anyone speaking. A topic in it can have formatting.
	func note(_ text: FormattedText) -> AttributedString {
		var result = small(text.string)

		format(&result, like: text, font: smallFont)

		return result
	}

	/// The text of a user with its formatting, links, highlights and perhaps smileys.
	func words(_ text: FormattedText, isAction: Bool = false, isFixedWidth: Bool = false) -> AttributedString {
		let string = text.string
		var result = AttributedString(string)
		let font = isFixedWidth ? codeFont : isAction ? font.italic() : font

		result.font = font
		result.foregroundColor = isAction ? secondaryColor : color
		format(&result, like: text, font: font)

		let formattedLinks = text.formattedParts.filter { $0.style.link != nil }.map { text.characters($0.range) }

		// An address in the text must not take the place of the one that a formatted link really has.
		for link in TextLink.all(in: string) where !formattedLinks.contains(where: { $0.overlaps(link.range) }) {
			if let range = Range(link.range, in: result) {
				setLink(link.url, in: range, of: &result)
			}
		}

		for highlight in options.highlights {
			for range in highlight.ranges(in: string).compactMap({ Range($0, in: result) }) {
				result[range].foregroundColor = Color(highlight.color)
			}
		}

		if options.showsSmileys, !isFixedWidth {
			let code = text.formattedParts.filter(\.style.isCode).map { text.characters($0.range) }

			for (range, picture) in Smileys.all(in: string).reversed() where !code.contains(where: { $0.overlaps(range) }) {
				if let range = Range(range, in: result) {
					result.characters.replaceSubrange(range, with: picture)
				}
			}
		}

		return marked(result)
	}

	private func setLink(_ url: URL, in range: Range<AttributedString.Index>, of text: inout AttributedString) {
		text[range].link = url
		text[range].underlineStyle = .single

		if hasOwnColors {
			text[range].foregroundColor = color
		}
	}

	private func format(_ result: inout AttributedString, like text: FormattedText, font: Font) {
		for (bytes, style) in text.formattedParts {
			guard let range = Range(text.characters(bytes), in: result) else { continue }

			if style.isCode {
				result[range].font = codeFont
				result[range].backgroundColor = color.opacity(0.08)
			} else if style.isBold || style.isItalic {
				let weighted = style.isBold ? font.bold() : font

				result[range].font = style.isItalic ? weighted.italic() : weighted
			}

			if style.isStruck {
				result[range].strikethroughStyle = .single
			}

			if let color = style.color {
				result[range].foregroundColor = Color(nsColor: color.shade(on: background))
			}

			if let link = style.link {
				setLink(link.url, in: range, of: &result)
			}
		}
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
