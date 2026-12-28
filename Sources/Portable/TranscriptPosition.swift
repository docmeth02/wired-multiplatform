import Foundation

/// See Views/TranscriptView.swift, where this is the text view itself. Here it only tells the view where to scroll, and
/// keeps its position while another page is shown.
@MainActor @Observable
final class TranscriptController {
	enum Target: Equatable {
		case start, end, pageUp, pageDown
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

	/// The view tells where it is.
	func moved(to metrics: Metrics) {
		self.metrics = metrics
		isAtEnd = metrics.isAtEnd

		if isAtEnd {
			didReachEnd()
		}
	}
}
