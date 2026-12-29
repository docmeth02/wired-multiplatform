#if !WIRED_WINDOW
import Foundation

// What TepUI has and the model needs, for its tests without a window.

typealias LocalizedStringResource = LocalizedText

struct NSWorkspace {
	static let shared = NSWorkspace()

	func open(_ url: URL) {}
}
#endif
