import Foundation

/// See Views/TranscriptView.swift, where this is the text view itself. Here it only tells the view where to scroll, and
/// keeps its position while another page is shown.
@MainActor @Observable
final class TranscriptController {
	enum Target: Equatable {
		case start, end, pageUp, pageDown
	}

	struct Request: Equatable {
		var number = 0
		var target = Target.end
	}

	private(set) var request = Request()

	/// Whether the user sees the end of the text, where new lines appear.
	@ObservationIgnored private(set) var isAtEnd = true
	/// How far down the user has read, unless that is the end.
	@ObservationIgnored private(set) var offset = 0.0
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
	func moved(to offset: Double, isAtEnd: Bool) {
		self.offset = offset
		self.isAtEnd = isAtEnd

		if isAtEnd {
			didReachEnd()
		}
	}
}
