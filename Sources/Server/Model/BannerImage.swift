import CPictures
import Foundation

// The model of the Mac app draws a banner that is too large into a smaller picture. This has only what it needs for that; the
// decoders are those of the system, see Sources/CPictures.

final class NSImage {
	/// What a picture is made of.
	struct Representation {
		fileprivate let data: Data

		func draw(in rect: NSRect) -> Bool {
			NSImage.drawn = (data, rect.size)

			return true
		}
	}

	/// Only set while a picture is drawn, on the main thread.
	private nonisolated(unsafe) static var drawn: (data: Data, size: NSSize)?

	/// As PNG.
	let data: Data
	let size: NSSize

	/// Any size that a banner may have before it is made smaller.
	private static func limits(pixels: Int32) -> wired_picture_limits {
		wired_picture_limits(maximum_width: 20_000, maximum_height: 20_000, maximum_area: 100_000_000, pixels: pixels)
	}

	private init?(_ data: Data, pixels: Int32) {
		guard let picture = Picture(data, limits: Self.limits(pixels: pixels), isEncoded: true) else { return nil }

		self.data = picture.bytes
		size = NSSize(width: picture.width, height: picture.height)
	}

	convenience init?(contentsOf url: URL) {
		guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 100_000_000,
			let data = try? Data(contentsOf: url) else { return nil }

		self.init(data, pixels: 4096)
	}

	convenience init?(contentsOfFile path: String) {
		self.init(contentsOf: URL(filePath: path))
	}

	/// A picture with what the function draws, without the empty space around it.
	init(size: NSSize, flipped: Bool, drawingHandler: (NSRect) -> Bool) {
		Self.drawn = nil
		_ = drawingHandler(NSRect(origin: .zero, size: size))

		let small = Self.drawn.flatMap { NSImage($0.data, pixels: Int32(max($0.size.width, $0.size.height, 1))) }

		Self.drawn = nil
		data = small?.data ?? Data()
		self.size = small?.size ?? size
	}

	var representations: [Representation] { [Representation(data: data)] }
	var tiffRepresentation: Data? { data }
}

struct NSBitmapImageRep {
	enum FileType { case png }

	private let data: Data

	init?(data: Data) {
		guard !data.isEmpty else { return nil }

		self.data = data
	}

	func representation(using type: FileType, properties: [String: Any]) -> Data? { data }
}
