import CoreGraphics
import CPictures
import Foundation

// What the shared sources use of Apple's module with this name. Headers and animations are read here, so that they are the same on both
// systems and nothing of a stranger is decoded before its size is known. The decoders for everything else are those of the system.

public typealias CFString = String
public typealias CFDictionary = [String: Any]

public let kCGImageSourceShouldCache = "ShouldCache", kCGImageSourceShouldCacheImmediately = "ShouldCacheImmediately"
public let kCGImageSourceCreateThumbnailFromImageAlways = "ThumbnailFromImageAlways", kCGImageSourceCreateThumbnailWithTransform = "ThumbnailWithTransform"
public let kCGImageSourceThumbnailMaxPixelSize = "ThumbnailMaxPixelSize"
public let kCGImageDestinationLossyCompressionQuality = "LossyCompressionQuality"

public let kCGImagePropertyPixelWidth = "PixelWidth", kCGImagePropertyPixelHeight = "PixelHeight", kCGImagePropertyOrientation = "Orientation"
public let kCGImagePropertyGIFDictionary = "GIF", kCGImagePropertyGIFUnclampedDelayTime = "UnclampedDelayTime", kCGImagePropertyGIFDelayTime = "DelayTime"

// The time, the place and the camera are never read, so a picture that is made smaller loses them.
public let kCGImagePropertyGPSDictionary = "GPS", kCGImagePropertyExifDictionary = "Exif", kCGImagePropertyTIFFDictionary = "TIFF"
public let kCGImagePropertyIPTCDictionary = "IPTC", kCGImagePropertyTIFFOrientation = "TIFFOrientation"

/// The most pixels that are decoded, whatever a picture claims to have.
private let maximumArea = 100_000_000
/// Larger animations stay still, and the system decodes their first frame.
private let maximumAnimatedArea = 2_500_000

public final class CGImageSource {
	fileprivate let data: Data
	fileprivate let header: PictureHeader
	fileprivate let animation: GIFAnimation?

	fileprivate init?(_ data: Data) {
		guard let header = PictureHeader(data) else { return nil }

		self.data = data
		self.header = header
		animation = header.type == "com.compuserve.gif" && header.width * header.height <= maximumAnimatedArea ? GIFAnimation(data) : nil
	}
}

public func CGImageSourceCreateWithData(_ data: CFData, _ options: CFDictionary?) -> CGImageSource? {
	CGImageSource(data)
}

public typealias CFURL = URL

public func CGImageSourceCreateWithURL(_ url: CFURL, _ options: CFDictionary?) -> CGImageSource? {
	(try? Data(contentsOf: url)).flatMap(CGImageSource.init)
}

public func CGImageSourceGetType(_ source: CGImageSource) -> CFString? {
	source.header.type
}

public func CGImageSourceGetCount(_ source: CGImageSource) -> Int {
	source.animation?.frames.count ?? 1
}

public func CGImageSourceCopyPropertiesAtIndex(_ source: CGImageSource, _ index: Int, _ options: CFDictionary?) -> CFDictionary? {
	// As numbers of Foundation, they can be taken as any type.
	var properties: CFDictionary = [
		kCGImagePropertyPixelWidth: NSNumber(value: source.header.width),
		kCGImagePropertyPixelHeight: NSNumber(value: source.header.height),
		kCGImagePropertyOrientation: NSNumber(value: source.header.orientation),
	]

	if let frames = source.animation?.frames, frames.indices.contains(index) {
		properties[kCGImagePropertyGIFDictionary] = [kCGImagePropertyGIFUnclampedDelayTime: NSNumber(value: frames[index].delay)] as CFDictionary
	}

	return properties
}

/// Always decodes the image itself, turned as it has to be seen.
public func CGImageSourceCreateThumbnailAtIndex(_ source: CGImageSource, _ index: Int, _ options: CFDictionary?) -> CGImage? {
	let side = max(options?[kCGImageSourceThumbnailMaxPixelSize] as? Int ?? maximumArea, 1)

	if let animation = source.animation {
		let longer = max(source.header.width, source.header.height)
		// Only by whole numbers while it plays, for the time that it takes: each frame is seen for a moment, and can be up to twice as
		// large. Whoever wants one picture has the first frame, and that size counts.
		let side = animation.isPlaying || index > 0 ? longer / max(longer / side, 1) : side

		return animation.image(at: index).flatMap { $0.shrunk(to: side).image }
	}

	guard index == 0 else { return nil }

	let header = source.header, area = header.width.multipliedReportingOverflow(by: header.height)

	guard !area.overflow, area.partialValue <= maximumArea else { return nil }

	// Whoever asks has only checked what the header says. The sides don't have to be the same: some decoders have turned the picture already.
	let limits = wired_picture_limits(maximum_width: Int32(area.partialValue), maximum_height: Int32(area.partialValue), maximum_area: Int64(area.partialValue), pixels: Int32(clamping: side),
		// The decoder for HEIC may have turned it, and knows that best.
		orientation: header.type == "public.heic" ? 0 : Int32(header.orientation))

	return source.data.withUnsafeBytes { bytes in
		Pixels(wired_picture_read(bytes.bindMemory(to: UInt8.self).baseAddress, bytes.count, limits))?.image
	}
}

// MARK: - Writing

public final class CGImageDestination {
	fileprivate let data: NSMutableData
	fileprivate let isPhoto: Bool
	fileprivate var image: CGImage?
	fileprivate var quality = 1.0

	fileprivate init(_ data: NSMutableData, isPhoto: Bool) {
		self.data = data
		self.isPhoto = isPhoto
	}
}

/// Only for one image as PNG or JPEG.
public func CGImageDestinationCreateWithData(_ data: NSMutableData, _ type: CFString, _ count: Int, _ options: CFDictionary?) -> CGImageDestination? {
	["public.png", "public.jpeg"].contains(type) && count == 1 ? CGImageDestination(data, isPhoto: type == "public.jpeg") : nil
}

public func CGImageDestinationAddImage(_ destination: CGImageDestination, _ image: CGImage, _ properties: CFDictionary?) {
	destination.image = image
	destination.quality = properties?[kCGImageDestinationLossyCompressionQuality] as? Double ?? 1
}

public func CGImageDestinationFinalize(_ destination: CGImageDestination) -> Bool {
	guard let image = destination.image else { return false }

	let file = image.rgbaData.withUnsafeBytes { pixels in
		wired_picture_write(pixels.bindMemory(to: UInt8.self).baseAddress, Int32(image.width), Int32(image.height), destination.isPhoto,
			Int32(min(max(destination.quality, 0), 1) * 100))
	}

	guard let bytes = file.bytes else { return false }

	destination.data.append(Data(bytes: bytes, count: file.size))
	free(bytes)

	return true
}
