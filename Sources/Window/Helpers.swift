import SwiftUI

// What the pages of the Mac app use from files with AppKit code.

/// See Views/AvatarView.swift.
struct AvatarView: View {
	let nick: String
	var icon: Icon?
	let size: CGFloat

	var body: some View {
		Group {
			if let icon {
				Image(decorative: icon.image, scale: 1)
					.resizable()
					.scaledToFit()
					.clipShape(shape)
			} else {
				Text(nick.prefix(1).uppercased())
					.font(.system(size: size * 0.43, weight: .semibold))
					.foregroundStyle(.white)
					.frame(width: size, height: size)
					.background(Color(nsColor: Avatar.color(of: nick)), in: shape)
			}
		}
		.frame(width: size, height: size)
		.accessibilityHidden(true)
	}

	private var shape: some Shape {
		RoundedRectangle(cornerRadius: size * 0.22)
	}
}

enum Avatar {
	private static let colors = colors([0x1F66C1, 0xA84B1F, 0x2F7D4C, 0xB0285A, 0x7747B3, 0x8A6206])
	/// The same colors for text on a dark background.
	private static let lightColors = colors([0x6CA8FF, 0xF0905F, 0x68C68A, 0xF47FA6, 0xB79AF7, 0xD9AE4E])

	private static func colors(_ values: [Int]) -> [NSColor] {
		values.map { rgb in
			NSColor(srgbRed: Double(rgb >> 16 & 0xFF) / 255, green: Double(rgb >> 8 & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255, alpha: 1)
		}
	}

	static func color(of nick: String) -> NSColor {
		colors[index(of: nick)]
	}

	/// The same color for the nick itself, which must be readable on the background of a text.
	static func textColor(of nick: String) -> NSColor {
		let index = index(of: nick)

		return NSColor(name: nil) { appearance in
			(appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? lightColors : colors)[index]
		}
	}

	/// The one for a white background.
	static func colorOnPaper(of nick: String) -> NSColor {
		colors[index(of: nick)]
	}

	private static func index(of nick: String) -> Int {
		nick.unicodeScalars.reduce(0) { $0 + Int($1.value) } % colors.count
	}
}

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
