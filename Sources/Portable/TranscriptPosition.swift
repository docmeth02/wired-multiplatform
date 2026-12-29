import Foundation

/// See Views/TranscriptView.swift, where this is the text view itself. Here it only tells the view where to scroll, and
/// keeps its position while another page is shown.
@MainActor @Observable
final class TranscriptController {
	enum Target: Equatable {
		case start, end, pageUp, pageDown
		/// Where the user begins to read: near the top.
		case opening(Transcript.Entry.ID)
		/// An entry that the user looks for.
		case entry(Transcript.Entry.ID)
	}

	/// Where the view is in the text.
	struct Metrics: Equatable {
		var offset = 0.0
		var height = 0.0
		var contentHeight = 0.0

		var isAtEnd: Bool { offset + height >= contentHeight - 10 }
	}

	struct Request: Equatable {
		var number = 0
		var target = Target.end
	}

	/// What is shown beside an entry.
	struct Panel: Equatable {
		var entryID: Transcript.Entry.ID
		/// Whether the user chooses any emoji there, instead of seeing the reactions.
		var isPicker = false
	}

	/// What is less than so many screens away is nearby.
	private static let nearbyScreens = 2

	private(set) var request = Request()
	/// There as long as the user searches the text.
	private(set) var search: TranscriptSearch?
	var panel: Panel?
	/// An entry that the user wanted to see, which is marked for a moment.
	private(set) var revealedID: Transcript.Entry.ID?

	/// Whether the user sees the end of the text, where new lines appear.
	@ObservationIgnored private(set) var isAtEnd = true
	/// Not observed: it changes with every step of scrolling, for which the text needn't be made again.
	@ObservationIgnored private(set) var metrics = Metrics()
	/// The entry that the user will see first, until the view shows it.
	@ObservationIgnored private(set) var openingID: Transcript.Entry.ID?
	/// The entries that the user sees at least a part of, in their order.
	@ObservationIgnored private(set) var visibleIDs: [Transcript.Entry.ID] = []
	/// The entries of the view, while there is one.
	@ObservationIgnored var entries: ArraySlice<Transcript.Entry>?

	@ObservationIgnored private let didReachEnd: () -> Void
	@ObservationIgnored private let didMove: () -> Void
	@ObservationIgnored private let didSelect: (Transcript.Entry.ID?) -> Void
	@ObservationIgnored private let didOpenQuote: (Transcript.Entry.ID) -> Void

	/// `didReachEnd` is called whenever the user sees the end of the text, `didMove` whenever another part of it is visible or
	/// has changed, `didSelect` with the entry that is selected, and `didOpenQuote` with the one above which the user has
	/// clicked on what it answers.
	init(didReachEnd: @escaping () -> Void = {}, didMove: @escaping () -> Void = {}, didSelect: @escaping (Transcript.Entry.ID?) -> Void = { _ in },
		didOpenQuote: @escaping (Transcript.Entry.ID) -> Void = { _ in }) {
		self.didReachEnd = didReachEnd
		self.didMove = didMove
		self.didSelect = didSelect
		self.didOpenQuote = didOpenQuote
	}

	func scroll(to target: Target) {
		request = Request(number: request.number + 1, target: target)
	}

	func scrollToEnd() {
		openingID = nil
		scroll(to: .end)
	}

	/// What a key asks for that moves through the text.
	func perform(_ target: Target) {
		openingID = nil
		scroll(to: target)
	}

	/// Shows an entry near the top as soon as the view can do that, or the end of the text if all that follows fits.
	func open(at id: Transcript.Entry.ID) {
		openingID = id
		isAtEnd = false
		scroll(to: .opening(id))
	}

	/// The view has gone to where the user begins.
	func opened() {
		openingID = nil
	}

	/// Goes to an entry because the user wants to see it.
	func reveal(_ id: Transcript.Entry.ID) {
		openingID = nil
		revealedID = id
		scroll(to: .entry(id))
	}

	/// The mark has been there long enough.
	func endRevealing(_ id: Transcript.Entry.ID) {
		if revealedID == id {
			revealedID = nil
		}
	}

	func openQuote(of id: Transcript.Entry.ID) {
		didOpenQuote(id)
	}

	/// Shows who has reacted to an entry, and emoji to add.
	func showReactions(to id: Transcript.Entry.ID) {
		if !visibleIDs.contains(id) {
			reveal(id)
		}

		panel = Panel(entryID: id)
	}

	/// Lets the user choose any emoji for an entry.
	func pickEmoji(for id: Transcript.Entry.ID) {
		panel = Panel(entryID: id, isPicker: true)
	}

	// MARK: - Position

	/// Whether the user is reading close to an entry or above it, so that what comes before it is needed soon. Without an
	/// entry, there is nothing to read yet.
	func isReading(near id: Transcript.Entry.ID?) -> Bool {
		guard let entries, openingID == nil, metrics.height > 0 else { return false }
		guard let id else { return true }
		guard let first = visibleIDs.first, let position = entries.firstIndex(where: { $0.id == first }),
			let other = entries.firstIndex(where: { $0.id == id }) else { return false }

		return position <= other + Self.nearbyScreens * visibleIDs.count
	}

	/// The last entry that the user sees at least a part of.
	var lastVisibleID: Transcript.Entry.ID? {
		openingID == nil ? visibleIDs.last : nil
	}

	/// The view tells where it is.
	func moved(to metrics: Metrics) {
		self.metrics = metrics

		guard openingID == nil else { return }

		isAtEnd = metrics.isAtEnd

		if isAtEnd {
			didReachEnd()
		}

		didMove()
	}

	/// The view tells which entries can be seen.
	func moved(to visibleIDs: [Transcript.Entry.ID]) {
		self.visibleIDs = visibleIDs

		if openingID == nil {
			didMove()
		}
	}

	// MARK: - Search

	/// Shows the field for the search, or gives it the focus.
	func find() {
		let search = search ?? TranscriptSearch()

		self.search = search
		search.takeFocus()
	}

	func findNext(forward: Bool) {
		guard let search else { return find() }

		search.move(forward: forward)
		showMatch()
	}

	/// Scrolls to the entry that was found.
	func showMatch() {
		if let id = search?.current {
			openingID = nil
			scroll(to: .entry(id))
		}
	}

	func endSearch() {
		search = nil
	}
}
