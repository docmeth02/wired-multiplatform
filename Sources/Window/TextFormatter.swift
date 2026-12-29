import SwiftUI

/// Knows the field for the menu with the formats.
@MainActor @Observable
final class FormattingFocus {
	/// That of the field that had the focus last, if it takes formatting. A menu takes the focus itself here.
	fileprivate(set) weak var formatter: TextFormatter?
}

/// The counterpart of Views/TextFormatter.swift. It has the text of a field and its formatting. The attributes for the look follow
/// from two others that only say what the text is.
@MainActor @Observable
final class TextFormatter {
	private enum CharacterStyleKey: AttributedStringKey {
		typealias Value = CharacterStyle
		static let name = "WiredCharacterStyle"
	}

	private enum LineStyleKey: AttributedStringKey {
		typealias Value = LineStyle
		static let name = "WiredLineStyle"
	}

	/// A line of the text and what it is by its last character.
	private struct Line {
		/// Without its end.
		var content: Range<AttributedString.Index>
		/// With its end, if it has one.
		var whole: Range<AttributedString.Index>
		var style: LineStyle?
	}

	static let size = 14.0

	/// What the user has selected, or how the next characters will be.
	private(set) var style = CharacterStyle()
	private var line = LineStyle()
	/// Whether the user is asked for the address of a link.
	var isEditingLink = false
	/// The text with its look, and what is selected in it.
	private(set) var content = AttributedString()
	private(set) var selection = AttributedTextSelection()

	/// Whether the field takes formatting now.
	@ObservationIgnored private(set) var isEnabled = false
	@ObservationIgnored weak var focus: FormattingFocus?
	/// What the lines of the field can be.
	var lineFormats = Set(LineFormat.allCases)
	/// The most characters of the field.
	@ObservationIgnored var characterLimit = Int.max
	/// Called with what the user has changed.
	@ObservationIgnored var didChange: (FormattedText) -> Void = { _ in }
	/// The text as it is known outside.
	@ObservationIgnored private(set) var shown = FormattedText()
	@ObservationIgnored private var lastBlock = 0

	// MARK: - Field

	/// Follows the focus of the field.
	func takeFocus() {
		focus?.formatter = isEnabled ? self : nil
	}

	func loseFocus() {
		if focus?.formatter === self {
			focus?.formatter = nil
		}
	}

	/// The server can begin or cease to take formatting while the field is shown.
	func enable(_ isEnabled: Bool, with text: FormattedText) {
		guard isEnabled != self.isEnabled else { return }

		self.isEnabled = isEnabled

		if !isEnabled {
			loseFocus()
		}

		show(text)
	}

	/// Shows another text, with the insertion point at its end.
	func show(_ text: FormattedText) {
		content = isEnabled ? attributedText(text) : plain(text.string)
		shown = text
		select(AttributedTextSelection(insertionPoint: content.endIndex))
	}

	/// Takes what the user has typed, deleted or pasted, but only as much as there is room for.
	func edit(_ text: AttributedString) {
		var text = text

		if text.characters.count > characterLimit {
			text = limited(text)
		}

		update(text)
	}

	private func limited(_ text: AttributedString) -> AttributedString {
		let old = Array(content.characters), new = Array(text.characters)
		let surplus = new.count - characterLimit
		let start = zip(old, new).prefix { $0 == $1 }.count
		let end = zip(old.dropFirst(start).reversed(), new.dropFirst(start).reversed()).prefix { $0 == $1 }.count
		let inserted = new.count - start - end

		// Deleting is always possible, also if there is still too much then.
		guard inserted > 0 else { return text }

		NSSound.beep()

		guard surplus <= inserted else { return content }

		var result = text
		let last = result.characters.index(result.startIndex, offsetBy: start + inserted)

		result.removeSubrange(result.characters.index(last, offsetBy: -surplus)..<last)

		return result
	}

	func select(_ selection: AttributedTextSelection) {
		var selection = selection
		let range = range(of: selection)

		if range.isEmpty {
			let isSame = self.selection == selection
			// What was chosen for the next characters stays as long as nothing moves.
			let attributes = isSame ? selection.typingAttributes(in: content) : typingAttributes(at: range.lowerBound, selection.typingAttributes(in: content))

			selection = AttributedTextSelection(insertionPoint: range.lowerBound, typingAttributes: attributes)
		}

		self.selection = selection
		updateState()
	}

	private func update(_ text: AttributedString) {
		var text = text

		if isEnabled {
			restyle(&text)
		}

		content = text
		shown = isEnabled ? formattedText(of: text) : FormattedText(String(text.characters))
		didChange(shown)
	}

	private func range(of selection: AttributedTextSelection) -> Range<AttributedString.Index> {
		switch selection.indices(in: content) {
		case .insertionPoint(let index): index..<index
		case .ranges(let ranges): ranges.ranges.first ?? content.endIndex..<content.endIndex
		}
	}

	/// The place where something would be typed.
	private var selectedRange: Range<AttributedString.Index> { range(of: selection) }

	/// The distance of the insertion point from the start in UTF-16, as `EmojiNames` counts. `nil` if something is selected.
	var insertionPoint: Int? {
		let range = selectedRange

		return range.isEmpty ? String(content.characters[content.startIndex..<range.lowerBound]).utf16.count : nil
	}

	var string: String { String(content.characters) }

	// MARK: - Look

	private func plain(_ string: String) -> AttributedString {
		var result = AttributedString(string)

		result.font = .system(size: Self.size)

		return result
	}

	private func attributes(for style: CharacterStyle, _ line: LineStyle?) -> AttributeContainer {
		var result = AttributeContainer()
		let isCode = style.isCode || line?.pre != nil
		var font = isCode ? Font.system(size: Self.size - 1, design: .monospaced) : .system(size: Self.size)

		if style.isBold { font = font.bold() }
		if style.isItalic { font = font.italic() }

		result.font = font

		if isCode { result.backgroundColor = .gray.opacity(0.18) }
		if style.isStruck { result.strikethroughStyle = .single }

		if let color = style.color {
			result.foregroundColor = Color(nsColor: color.shade(on: .textBackgroundColor))
		}

		// A click must not open it, but move the insertion point.
		if style.link != nil {
			result.underlineStyle = .single
			result.foregroundColor = .accentColor
		}

		if style != CharacterStyle() { result[CharacterStyleKey.self] = style }
		if let line, line != LineStyle() { result[LineStyleKey.self] = line }

		return result
	}

	private func restyle(_ text: inout AttributedString) {
		// A line is what its end is: a character that was typed at its start may still belong to the line above.
		for line in lines(of: text) {
			for (range, style) in text[line.whole].runs.map({ ($0.range, $0.attributes[CharacterStyleKey.self]) }) {
				text[range].setAttributes(attributes(for: line.style?.pre == nil ? style ?? CharacterStyle() : CharacterStyle(), line.style))
			}
		}
	}

	private func lines(of text: AttributedString, touching selection: Range<AttributedString.Index>? = nil) -> [Line] {
		let characters = text.characters
		var lines: [Line] = []
		var start = text.startIndex

		while start < text.endIndex {
			let end = characters[start...].firstIndex(where: \.endsLine) ?? text.endIndex
			let next = end < text.endIndex ? characters.index(after: end) : end
			let last = end > start ? characters.index(before: end) : start

			if let selection, selection.lowerBound > end || (selection.lowerBound == next && end == text.endIndex && start == next) {
				start = next
				continue
			}

			if let selection, selection.upperBound < start || (selection.upperBound == start && !selection.isEmpty && start > selection.lowerBound) { break }

			lines.append(Line(content: start..<end, whole: start..<next, style: text.runs[last].attributes[LineStyleKey.self]))
			start = next
		}

		return lines
	}

	private func nextBlock() -> Int {
		lastBlock += 1

		return lastBlock
	}

	// MARK: - Formatting

	private func attributedText(_ text: FormattedText) -> AttributedString {
		var result = AttributedString(text.string)

		func range(_ bytes: Range<Int>) -> Range<AttributedString.Index>? {
			Range(text.characters(bytes), in: result)
		}

		for (bytes, style) in text.formattedParts {
			if let range = range(bytes) {
				result[range][CharacterStyleKey.self] = style
			}
		}

		if text.hasBlocks {
			var quotes: [Range<Int>: Int] = [:]
			var codes: [Range<Int>: Int] = [:]
			var items: [Range<Int>: Int] = [:]
			var styles: [(Range<AttributedString.Index>, LineStyle)] = []

			for line in text.lines where !line.isPlain {
				var style = LineStyle()

				if let quote = line.quote {
					style.quote = quotes[quote] ?? nextBlock()
					quotes[quote] = style.quote
				}

				if let item = line.item {
					style.item = items[item.range] ?? nextBlock()
					items[item.range] = style.item

					switch item.kind {
					case .item(let depth): style.depth = depth
					case .number(let depth): (style.depth, style.isNumbered) = (depth, true)
					default: break
					}
				}

				if let pre = line.pre {
					style.pre = codes[pre] ?? nextBlock()
					codes[pre] = style.pre
				}

				// With the line feed, which is all that an empty line has.
				if let range = range(line.range.lowerBound..<min(line.range.upperBound + 1, text.string.utf8.count)) {
					styles.append((range, style))
				}
			}

			for (range, style) in styles where !range.isEmpty {
				result[range][LineStyleKey.self] = style
			}
		}

		restyle(&result)

		return result
	}

	/// The text of the field with its formatting.
	private func formattedText(of text: AttributedString) -> FormattedText {
		let string = String(text.characters)
		var parts: [(Range<Int>, CharacterStyle)] = []
		var position = 0

		for run in text.runs {
			let length = String(text.characters[run.range]).utf8.count

			if let style = run.attributes[CharacterStyleKey.self] {
				parts.append((position..<position + length, style))
			}

			position += length
		}

		var blocks: [TextStyle] = []
		/// The places of the blocks that the last line belongs to.
		var open: [Int: Int] = [:]
		position = 0

		for line in lines(of: text) {
			let range = position..<position + String(text.characters[line.content]).utf8.count

			position += String(text.characters[line.whole]).utf8.count

			guard let style = line.style else {
				open = [:]
				continue
			}

			let item = style.isNumbered ? TextStyle.Kind.number(depth: style.depth) : .item(depth: style.depth)
			var continued: [Int: Int] = [:]

			for (block, kind) in [(style.quote, TextStyle.Kind.quote), (style.item, item), (style.pre, .pre)] {
				guard let block else { continue }

				if let index = open[block] {
					blocks[index].range = blocks[index].range.lowerBound..<range.upperBound
					continued[block] = index
				} else {
					blocks.append(TextStyle(kind: kind, range: range))
					continued[block] = blocks.count - 1
				}
			}

			open = continued
		}

		return parts.isEmpty && blocks.isEmpty ? FormattedText(string) : FormattedText(string, parts: parts, blocks: blocks)
	}

	/// How something would look that is typed at a place where the insertion point has moved to.
	private func typingAttributes(at index: AttributedString.Index, _ attributes: AttributeContainer) -> AttributeContainer {
		guard isEnabled else {
			var result = AttributeContainer()

			result.font = .system(size: Self.size)

			return result
		}

		var style = attributes[CharacterStyleKey.self] ?? CharacterStyle()

		// What follows a link doesn't belong to it.
		if let link = style.link, index >= content.endIndex || content.runs[index].attributes[CharacterStyleKey.self]?.link != link {
			style.link = nil
		}

		let line = lineAtEnd(for: index) ? attributes[LineStyleKey.self] : lines(of: content, touching: index..<index).last?.style

		return self.attributes(for: style, line)
	}

	/// Whether nothing but the attributes for typing knows what the line at the insertion point is.
	private func lineAtEnd(for index: AttributedString.Index) -> Bool {
		index == content.endIndex && (index == content.startIndex || content.characters[content.characters.index(before: index)].endsLine)
	}

	// MARK: - State

	/// The formatting that all of the selection has.
	private func updateState() {
		guard isEnabled else { return }

		let range = selectedRange
		let typing = selection.typingAttributes(in: content)
		var style = typing[CharacterStyleKey.self] ?? CharacterStyle()
		var line = typing[LineStyleKey.self] ?? LineStyle()

		if !range.isEmpty {
			style = content[range].runs.map { $0.attributes[CharacterStyleKey.self] ?? CharacterStyle() }.reduce(nil) { $0?.common(with: $1) ?? $1 } ?? style
			line = lines(of: content, touching: range).first?.style ?? LineStyle()
		}

		if style != self.style {
			self.style = style
		}

		if line != self.line {
			self.line = line
		}
	}

	func has(_ format: CharacterFormat) -> Bool {
		style[format]
	}

	func has(_ format: LineFormat) -> Bool {
		line.has(format)
	}

	/// Text of fixed width has no other formatting.
	var canFormatCharacters: Bool {
		line.pre == nil
	}

	// MARK: - Changes

	func toggle(_ format: CharacterFormat) {
		let isOn = !style[format]

		changeCharacters { style in
			style[format] = isOn
		}
	}

	func setColor(_ color: TextColor?) {
		changeCharacters { style in
			style.color = color

			if color != nil {
				style.isCode = false
			}
		}
	}

	func removeFormatting() {
		change { content, range in
			for line in lines(of: content, touching: range) {
				content[line.whole][LineStyleKey.self] = nil
			}

			if !range.isEmpty {
				content[range][CharacterStyleKey.self] = nil
			}
		}
		setTyping(CharacterStyle(), nil)
	}

	/// Changes the selection, or what is typed next if there is none.
	private func changeCharacters(_ change: (inout CharacterStyle) -> Void) {
		guard canFormatCharacters else { return }

		guard selectedRange.isEmpty else {
			return self.change { content, range in
				for (part, style) in content[range].runs.map({ ($0.range, $0.attributes[CharacterStyleKey.self]) }) {
					var style = style ?? CharacterStyle()

					change(&style)
					content[part][CharacterStyleKey.self] = style == CharacterStyle() ? nil : style
				}
			}
		}

		var style = style

		change(&style)
		setTyping(style, line)
	}

	private func setTyping(_ style: CharacterStyle, _ line: LineStyle?) {
		if selectedRange.isEmpty {
			selection = AttributedTextSelection(insertionPoint: selectedRange.lowerBound, typingAttributes: attributes(for: style, line))
		}

		updateState()
	}

	/// Changes the formatting. The characters stay the same, and with them what is selected.
	private func change(_ action: (inout AttributedString, Range<AttributedString.Index>) -> Void) {
		guard isEnabled else { return }

		var changed = content
		let range = selectedRange
		let (start, end) = (offset(of: range.lowerBound), offset(of: range.upperBound))
		let typing = selection.typingAttributes(in: content)

		action(&changed, range)
		update(changed)

		selection = start == end ? AttributedTextSelection(insertionPoint: index(at: start), typingAttributes: typing) :
			AttributedTextSelection(range: index(at: start)..<index(at: end))
		updateState()
	}

	private func offset(of index: AttributedString.Index) -> Int {
		content.characters.distance(from: content.startIndex, to: index)
	}

	private func index(at offset: Int) -> AttributedString.Index {
		content.characters.index(content.startIndex, offsetBy: offset, limitedBy: content.endIndex) ?? content.endIndex
	}

	func toggle(_ format: LineFormat) {
		guard isEnabled else { return }

		let isOn = !line.has(format)
		let block = nextBlock()
		/// New numbers for the items in the selection, whose other lines must not be in the same quotation.
		var items: [Int: Int] = [:]

		func changed(_ style: LineStyle?) -> LineStyle {
			guard isOn || style?.has(format) == true else { return style ?? LineStyle() }

			var style = style ?? LineStyle()

			if isOn, format == .fixedWidth {
				return LineStyle(pre: block)
			}

			style.pre = nil

			switch format {
			case .quote:
				style.quote = isOn ? block : nil

				if let item = style.item {
					style.item = items[item] ?? nextBlock()
					items[item] = style.item
				}

			case .bullets, .numbers:
				style.item = isOn ? nextBlock() : nil
				style.isNumbered = format == .numbers

			case .fixedWidth: break
			}

			return style
		}

		let position = selectedRange.lowerBound

		if selectedRange.isEmpty, lineAtEnd(for: position) {
			return setTyping(style, changed(line))
		}

		change { content, range in
			for line in lines(of: content, touching: range) {
				content[line.whole][LineStyleKey.self] = changed(line.style)
			}
		}

		if selectedRange.isEmpty {
			let line = lines(of: content, touching: selectedRange).last?.style

			setTyping(line?.pre == nil ? style : CharacterStyle(), line)
		}
	}

	// MARK: - Links

	/// The link at the insertion point, with all of its text.
	private var linkRange: Range<AttributedString.Index>? {
		guard let link = style.link else { return nil }

		let position = selectedRange.lowerBound
		var ranges: [Range<AttributedString.Index>] = []

		// The text of a link can have parts with other formatting.
		for run in content.runs where run.attributes[CharacterStyleKey.self]?.link == link {
			if let last = ranges.last, last.upperBound == run.range.lowerBound {
				ranges[ranges.count - 1] = last.lowerBound..<run.range.upperBound
			} else {
				ranges.append(run.range)
			}
		}

		return ranges.first { $0.lowerBound <= position && position <= $0.upperBound }
	}

	/// The address to begin with when the user makes or changes a link.
	var proposedAddress: String {
		if let link = style.link { return link.string }

		let text = String(content.characters[selectedRange])

		return TextLink.all(in: text).first { $0.range == text.startIndex..<text.endIndex }?.url.absoluteString ?? ""
	}

	/// Lets the selection lead to an address. Without a selection, this changes the link at the insertion point or inserts the address.
	func setLink(_ address: LinkAddress?) {
		guard canFormatCharacters else { return }

		if selectedRange.isEmpty {
			if let linkRange {
				selection = AttributedTextSelection(range: linkRange)
			} else if let address {
				var style = style

				style.link = address
				insert(FormattedText(address.string, parts: [(0..<address.string.utf8.count, style)], blocks: []))

				return
			}
		}

		changeCharacters { $0.link = address }
		select(AttributedTextSelection(insertionPoint: selectedRange.upperBound))
	}

	/// Inserts a text with its formatting. Text within a line belongs to its blocks.
	func insert(_ text: FormattedText) {
		let room = max(characterLimit - content.characters.count + content.characters[selectedRange].count, 0)
		let length = text.string.prefix(room).utf8.count

		if length < text.string.utf8.count {
			NSSound.beep()
		}

		let text = text[0..<length].with(lineFormats)

		guard !text.isEmpty else { return }

		var inserted = isEnabled ? attributedText(text) : plain(text.string)

		if isEnabled, !text.hasBlocks, line != LineStyle() {
			inserted[LineStyleKey.self] = line
		}

		replace(selectedRange, with: inserted)
	}

	/// Whether a part of the text is code or belongs to a link.
	func hasLiteralText(in range: NSRange) -> Bool {
		guard let range = Range(range, in: string).flatMap({ Range($0, in: content) }) else { return true }

		return content[range].runs.contains { run in
			let style = run.attributes[CharacterStyleKey.self]

			return style?.isCode == true || style?.link != nil || run.attributes[LineStyleKey.self]?.pre != nil
		}
	}

	/// Replaces a part of the text by another one with the same formatting.
	func replace(_ range: NSRange, with text: String) {
		if let range = Range(range, in: string).flatMap({ Range($0, in: content) }), !range.isEmpty {
			replace(range, with: AttributedString(text, attributes: content.runs[range.lowerBound].attributes))
		}
	}

	private func replace(_ range: Range<AttributedString.Index>, with text: AttributedString) {
		let end = offset(of: range.lowerBound) + text.characters.count
		var changed = content

		changed.replaceSubrange(range, with: text)
		update(changed)
		select(AttributedTextSelection(insertionPoint: index(at: end)))
	}

	/// Begins a new line, which is another item in a list. An empty item ends the list.
	func insertNewline() {
		guard content.characters.count - content.characters[selectedRange].count < characterLimit else { return NSSound.beep() }

		let range = selectedRange
		var line = line

		if isEnabled, line.item != nil {
			let isEmpty = lineAtEnd(for: range.lowerBound) || lines(of: content, touching: range).allSatisfy { $0.content.isEmpty }

			if isEmpty {
				return toggle(line.isNumbered ? .numbers : .bullets)
			}

			line.item = nextBlock()
		}

		let position = offset(of: range.lowerBound) + 1
		let typing = isEnabled ? attributes(for: style, self.line) : content.runs.first?.attributes ?? AttributeContainer()
		var changed = content

		changed.replaceSubrange(range, with: AttributedString("\n", attributes: typing))

		let start = changed.characters.index(changed.startIndex, offsetBy: position)

		// What comes after it goes to the new line.
		if isEnabled, start < changed.endIndex, let rest = lines(of: changed, touching: start..<start).last, rest.whole.lowerBound == start {
			changed[rest.whole][LineStyleKey.self] = line == LineStyle() ? nil : line
		}

		update(changed)
		selection = AttributedTextSelection(insertionPoint: index(at: position), typingAttributes: isEnabled ? attributes(for: style, line) : typing)
		updateState()
	}
}

private extension Character {
	/// Of all characters that begin a new line, only these separate the lines of a message.
	var endsLine: Bool { self == "\n" || self == "\r\n" }
}
