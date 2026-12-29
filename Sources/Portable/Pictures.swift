import CPictures
import Foundation

#if WIRED_WINDOW
import SwiftUI
#else
/// See that of TepUI.
struct CGImage: Equatable, Sendable {
	let width: Int
	let height: Int
	let bytesPerRow: Int
	let pixels: Data
}
#endif

/// See Model/Icon.swift. The decoders are those of the system, see Sources/CPictures.
struct Icon: Equatable, Sendable {
	private static let maximumBytes = 256 * 1024
	private static let maximumPixels = 256
	private static let decodedPixels = 64

	// Limits for the file that the user chooses, which can be a photo.
	private static let maximumFileBytes = 100_000_000
	private static let maximumFilePixels = 100_000_000

	let image: CGImage

	/// Returns `nil` for everything but a small picture in a usual format.
	init?(_ data: Data) {
		guard data.count <= Self.maximumBytes,
			let image = CGImage.checked(data, maximumPixels: Self.maximumPixels, decodedPixels: Self.decodedPixels) else { return nil }

		self.image = image
	}

	/// Makes the picture of the user from any image file, small enough for all servers.
	static func data(from url: URL) async -> Data? {
		try? await runInThread { read(url) }
	}

	private static func read(_ url: URL) -> Data? {
		guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]), values.isRegularFile == true,
			let size = values.fileSize, size <= maximumFileBytes, let data = try? Data(contentsOf: url) else { return nil }

		let limits = wired_picture_limits(maximum_width: Int32(maximumFilePixels), maximum_height: Int32(maximumFilePixels),
			maximum_area: Int64(maximumFilePixels), pixels: Int32(decodedPixels))

		return Picture(data, limits: limits, isEncoded: true)?.bytes
	}
}

extension CGImage {
	/// Decodes a picture from a server only if it has a usual format and size.
	static func checked(_ data: Data, maximumPixels: Int, decodedPixels: Int) -> CGImage? {
		let limits = wired_picture_limits(maximum_width: Int32(maximumPixels), maximum_height: Int32(maximumPixels),
			maximum_area: Int64(maximumPixels * maximumPixels), pixels: Int32(decodedPixels))

		return Picture(data, limits: limits, isEncoded: false).flatMap(\.image)
	}

	/// Decodes any image in a size that fits a screen, whatever size it claims to have.
	static func shown(_ data: Data) -> CGImage? {
		let limits = wired_picture_limits(maximum_width: Int32(maximumShownArea), maximum_height: Int32(maximumShownArea),
			maximum_area: Int64(maximumShownArea), pixels: 4096)

		return Picture(data, limits: limits, isEncoded: false).flatMap(\.image)
	}

	private static let maximumShownArea = 100_000_000
}

/// What `wired_picture_read()` made of a picture.
private struct Picture {
	let width: Int
	let height: Int
	let bytes: Data

	/// Of one that is not encoded.
	var image: CGImage? {
		#if WIRED_WINDOW
		CGDataProvider(data: bytes).flatMap { provider in
			CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
				bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue), provider: provider)
		}
		#else
		CGImage(width: width, height: height, bytesPerRow: width * 4, pixels: bytes)
		#endif
	}

	init?(_ data: Data, limits: wired_picture_limits, isEncoded: Bool) {
		let picture = data.withUnsafeBytes { wired_picture_read($0.bindMemory(to: UInt8.self).baseAddress, $0.count, limits, isEncoded) }

		guard let bytes = picture.bytes else { return nil }

		width = Int(picture.width)
		height = Int(picture.height)
		self.bytes = Data(bytes: bytes, count: picture.size)
		free(bytes)
	}
}
