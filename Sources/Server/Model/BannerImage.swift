import CoreGraphics
import Foundation
import ImageIO

// What the model of the Mac app needs of AppKit for the banner. The decoders are those of the system, see Sources/Modules/ImageIO.

final class NSImage {
	private static let bannerSize = NSSize(width: 200, height: 32)

	/// As PNG.
	let data: Data
	let size: NSSize

	/// An empty one.
	init() {
		data = Data()
		size = .zero
	}

	private init?(_ data: Data, pixels: Int) {
		guard let source = CGImageSourceCreateWithData(data, nil), source.dimensions?.isAllowed == true,
			let image = source.image(maximumSide: pixels), let file = image.file(as: .png) else { return nil }

		self.data = file
		size = NSSize(width: image.width, height: image.height)
	}

	convenience init?(contentsOf url: URL) {
		guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 100_000_000,
			let data = try? Data(contentsOf: url) else { return nil }

		self.init(data, pixels: 4096)
	}

	convenience init?(contentsOfFile path: String) {
		self.init(contentsOf: URL(filePath: path))
	}

	/// In the size in which clients show a banner; smaller images stay as they are.
	var scaledToBanner: NSImage {
		let scale = min(Self.bannerSize.width / size.width, Self.bannerSize.height / size.height)

		return scale < 1 ? NSImage(data, pixels: max(Int((max(size.width, size.height) * scale).rounded()), 1)) ?? self : self
	}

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
