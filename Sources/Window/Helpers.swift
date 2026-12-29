import SwiftUI

// What the pages of the Mac app use from files with AppKit code.

@MainActor var NSApp: NSApplication! { .shared }

extension NSApplication {
	struct Event {
		enum Kind { case keyDown }
		enum SpecialKey { case carriageReturn }

		let type: Kind
		let specialKey: SpecialKey?
		let characters: String?
	}

	/// The views only ask for it because of a fault in macOS 14.
	var currentEvent: Event? { nil }

	/// The lists here keep the focus while the user moves through them.
	var isMovingThroughList: Bool { false }
}

/// The pointer keeps its shape above the lines between the parts of a page.
struct NSCursor {
	static let arrow = NSCursor(), resizeLeftRight = NSCursor()

	func set() {}
}

extension View {
	/// Gives the focus to this view when the page or sheet opens, so that the keys work at once.
	func focusedOnOpening(_ isWanted: Bool = true) -> some View {
		modifier(OpeningFocus(isWanted: isWanted))
	}
}

private struct OpeningFocus: ViewModifier {
	let isWanted: Bool

	@FocusState private var isFocused

	func body(content: Content) -> some View {
		content
			.focused($isFocused)
			.onAppear {
				if isWanted {
					isFocused = true
				}
			}
	}
}
