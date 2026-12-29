import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

extension UTType {
	static let ico = UTType(identifier: "com.microsoft.ico", preferredFilenameExtension: "ico", preferredMIMEType: "image/x-icon", supertypes: ["public.image"])
}

extension CGImage {
	private static let shownTypes: Set<UTType> = [.png, .jpeg, .gif, .tiff, .bmp, .ico, .webP, .heic]

	/// Decodes a picture from a server in a size that fits a screen, if it has a usual format.
	static func shown(_ data: Data) -> CGImage? {
		guard let source = CGImageSourceCreateWithData(data, nil), let type = CGImageSourceGetType(source).flatMap({ UTType($0) }),
			shownTypes.contains(type), source.dimensions?.isAllowed == true else { return nil }

		return source.image(maximumSide: 4096)
	}
}
