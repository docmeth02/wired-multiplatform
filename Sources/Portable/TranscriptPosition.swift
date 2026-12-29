import Foundation

/// See Views/TranscriptView.swift, where this is the text view itself. Here it only tells the view where to scroll, and
/// keeps its position while another page is shown.
@MainActor @Observable
final class TranscriptController {
	enum Target: Equatable {
		case start, end, pageUp, pageDown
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

	private(set) var request = Request()
	/// There as long as the user searches the text.
	private(set) var search: TranscriptSearch?

	/// Whether the user sees the end of the text, where new lines appear.
	@ObservationIgnored private(set) var isAtEnd = true
	/// Not observed: it changes with every step of scrolling, for which the text needn't be made again.
	@ObservationIgnored private(set) var metrics = Metrics()
	@ObservationIgnored private let didReachEnd: () -> Void

	/// `didReachEnd` is called whenever the user sees the end of the text.
	init(didReachEnd: @escaping () -> Void) {
		self.didReachEnd = didReachEnd
	}

	func scroll(to target: Target) {
		request = Request(number: request.number + 1, target: target)
	}

	func scrollToEnd() {
		scroll(to: .end)
	}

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
			scroll(to: .entry(id))
		}
	}

	func endSearch() {
		search = nil
	}

	/// The view tells where it is.
	func moved(to metrics: Metrics) {
		self.metrics = metrics
		isAtEnd = metrics.isAtEnd

		if isAtEnd {
			didReachEnd()
		}
	}
}
