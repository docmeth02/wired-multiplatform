import Foundation

// Nothing decodes pictures here yet. A port would use the decoders of its UI framework, or libraries of their own.

#if WIRED_WINDOW
import CoreGraphics
#else
struct CGImage: Equatable, Sendable {
	var width = 0, height = 0, bytesPerRow = 0
}
#endif

struct Icon: Equatable, Sendable {
	let data: Data

	init?(_ data: Data) {
		guard data.count <= 256 * 1024 else { return nil }

		self.data = data
	}

	static func ofProfile(_ data: Data) -> Icon? { Icon(data) }
}

extension CGImage {
	static func checked(_ data: Data, maximumPixels: Int, decodedPixels: Int) -> CGImage? { nil }
}
