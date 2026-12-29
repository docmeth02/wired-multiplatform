import CoreGraphics
import Foundation
import ImageIO
#if WIRED_WINDOW
import SwiftUI
#endif

/// See Model/BannerImage.swift.
extension NSImage {
	private static let bannerSize = CGSize(width: 200, height: 32)

	/// A PNG for the server, not larger than clients show a banner.
	func bannerData(maximumBytes: Int) -> Data? {
		#if WIRED_WINDOW
		guard let data = pngData(), let source = CGImageSourceCreateWithData(data, nil), let dimensions = source.dimensions, dimensions.isAllowed else { return nil }

		let scale = min(Self.bannerSize.width / Double(dimensions.width), Self.bannerSize.height / Double(dimensions.height), 1)
		let side = max((Double(max(dimensions.width, dimensions.height)) * scale).rounded(), 1)

		return source.image(maximumSide: Int(side))?.file(as: .png).flatMap { $0.count <= maximumBytes ? $0 : nil }
		#else
		nil
		#endif
	}
}
