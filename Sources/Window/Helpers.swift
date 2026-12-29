import CDialogs
import SwiftUI

// What the pages of the Mac app use from files with AppKit code.

@MainActor var NSApp: NSApplication! { .shared }

extension NSApplication {
	struct Event {
		enum Kind { case keyDown, leftMouseDown, leftMouseUp }
		enum SpecialKey { case carriageReturn }

		let type: Kind
		let modifierFlags: EventModifiers
		/// Return is only asked for because of a fault in macOS 14.
		let specialKey: SpecialKey? = nil
		let characters: String? = nil
	}

	/// What the user has just done. A list of topics opens one after a click, but not when the user moves through it with a key.
	var currentEvent: Event? {
		let input = wired_last_input()

		return Event(type: input.is_key ? .keyDown : .leftMouseUp, modifierFlags: input.has_control ? .command : [])
	}

	/// The lists here keep the focus while the user moves through them.
	var isMovingThroughList: Bool { false }
}

// The shared views only use these for the place of the picker for emoji, which is in the middle of the window here.
extension NSWindow {
	var mouseLocationOutsideOfEventStream: NSPoint { .zero }
}

extension NSView {
	func convert(_ point: NSPoint, from view: NSView?) -> NSPoint { point }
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
				// From now on it is known what the user does last, also for the first key.
				_ = NSApp.currentEvent

				if isWanted {
					isFocused = true
				}
			}
	}
}

extension View {
	/// See Views/WindowVisibility.swift. Neither system tells whether something else hides the window.
	func onVisibilityChange(perform action: @escaping (Bool) -> Void) -> some View {
		onAppear { action(true) }
			.onDisappear { action(false) }
	}
}

extension TextColor {
	/// A dot in this color for a menu.
	@MainActor var image: NSImage { Self.images[self] ?? NSImage(size: CGSize(width: 12, height: 12)) }

	@MainActor private static let images = Dictionary(uniqueKeysWithValues: allCases.compactMap { color in
		CGImage.dot(color.shade(on: .gray), side: 24).map { (color, NSImage(cgImage: $0, size: CGSize(width: 12, height: 12))) }
	})
}

private extension CGImage {
	static func dot(_ color: NSColor, side: Int) -> CGImage? {
		let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
			bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)

		context?.setFillColor(color.cgColor)
		context?.fillEllipse(in: CGRect(x: 2, y: 2, width: side - 4, height: side - 4))

		return context?.makeImage()
	}
}
