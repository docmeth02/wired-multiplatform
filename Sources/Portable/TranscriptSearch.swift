import Foundation

/// Finds a text in a chat, one message at a time.
@MainActor @Observable
final class TranscriptSearch {
	var text = ""
	/// Changes whenever the field should get the focus.
	private(set) var focusRequest = 0
	/// The entries with the text, from the oldest to the newest.
	private(set) var matches: [Transcript.Entry.ID] = []
	private(set) var current: Transcript.Entry.ID?

	/// The place of the current entry among the others, from 1.
	var position: Int? {
		current.flatMap(matches.firstIndex).map { $0 + 1 }
	}

	func takeFocus() {
		focusRequest += 1
	}

	/// Looks through the entries again, because the text or the chat has changed. It begins with the newest.
	func update(_ entries: ArraySlice<Transcript.Entry>) {
		matches = text.isEmpty ? [] : entries.filter { !Self.ranges(of: text, in: $0.plainText, isFirstEnough: true).isEmpty }.map(\.id)

		if current.map(matches.contains) != true {
			current = matches.last
		}
	}

	/// Goes to the next or previous entry, and from the last one to the first.
	func move(forward: Bool) {
		guard let position, !matches.isEmpty else { return }

		current = matches[(position - 1 + (forward ? 1 : matches.count - 1)) % matches.count]
	}

	/// Neither case nor accents matter.
	static func ranges(of text: String, in string: String, isFirstEnough: Bool = false) -> [Range<String.Index>] {
		var ranges: [Range<String.Index>] = []
		var start = string.startIndex

		while !text.isEmpty, start < string.endIndex,
			let range = string.range(of: text, options: [.caseInsensitive, .diacriticInsensitive], range: start..<string.endIndex), !range.isEmpty {
			ranges.append(range)
			start = range.upperBound

			if isFirstEnough { break }
		}

		return ranges
	}
}
