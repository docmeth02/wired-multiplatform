import SwiftUI

// What the pages of the Mac app use from files with AppKit code. These look alike but do less.

struct NSColor: Hashable {
	var rgb = 0
}

extension Color {
	init(nsColor: NSColor) {
		self.init(red: Double(nsColor.rgb >> 16 & 0xFF) / 255, green: Double(nsColor.rgb >> 8 & 0xFF) / 255, blue: Double(nsColor.rgb & 0xFF) / 255)
	}
}

enum Avatar {
	private static let colors = [0x1F66C1, 0xA84B1F, 0x2F7D4C, 0xB0285A, 0x7747B3, 0x8A6206]

	static func textColor(of nick: String) -> NSColor {
		NSColor(rgb: colors[nick.unicodeScalars.reduce(0) { $0 + Int($1.value) } % colors.count])
	}
}

struct AvatarView: View {
	let nick: String
	var icon: Icon?
	let size: CGFloat

	var body: some View {
		Text(nick.prefix(1).uppercased())
			.font(.system(size: size * 0.43, weight: .semibold))
			.foregroundStyle(.white)
			.frame(width: size, height: size)
			.background(Color(nsColor: Avatar.textColor(of: nick)), in: RoundedRectangle(cornerRadius: size * 0.22))
			.accessibilityHidden(true)
	}
}

struct LinkedText: View {
	let text: FormattedText

	var body: some View {
		Text(verbatim: text.string).textSelection(.enabled)
	}
}

struct AccountBoardsView<Editor, Boards, Power>: View {
	let editor: Editor
	let boards: Boards
	let power: Power

	var body: some View { EmptyView() }
}

extension View {
	func focusedOnOpening(_ isWanted: Bool = true) -> some View { self }
	func chatText() -> some View { font(.system(size: 14)) }
}
