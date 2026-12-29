import CoreGraphics
import CPictures
import Foundation

/// Lines of red, green, blue and alpha without gaps.
struct Pixels {
	var width: Int
	var height: Int
	var bytes: [UInt8]

	var image: CGImage? {
		CGDataProvider(data: Data(bytes)).flatMap { provider in
			CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
				bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue), provider: provider)
		}
	}

	/// The mean of all pixels that become one, where those that can be seen through count less.
	func shrunk(to side: Int) -> Pixels {
		let longer = max(width, height)

		guard longer > side else { return self }

		let newWidth = max(width * side / longer, 1), newHeight = max(height * side / longer, 1)
		var result = Pixels(width: newWidth, height: newHeight, bytes: [])

		result.bytes = [UInt8](unsafeUninitializedCapacity: newWidth * newHeight * 4) { target, count in
			bytes.withUnsafeBufferPointer { source in
				for y in 0..<newHeight {
					let top = y * height / newHeight, bottom = max((y + 1) * height / newHeight, top + 1)

					for x in 0..<newWidth {
						let left = x * width / newWidth, right = max((x + 1) * width / newWidth, left + 1)
						var red = 0, green = 0, blue = 0, alpha = 0

						for line in top..<bottom {
							for column in left..<right {
								let position = (line * width + column) * 4, share = Int(source[position + 3])

								red += Int(source[position]) * share
								green += Int(source[position + 1]) * share
								blue += Int(source[position + 2]) * share
								alpha += share
							}
						}

						let position = (y * newWidth + x) * 4, divisor = max(alpha, 1)

						target[position] = UInt8(red / divisor)
						target[position + 1] = UInt8(green / divisor)
						target[position + 2] = UInt8(blue / divisor)
						target[position + 3] = UInt8(alpha / ((bottom - top) * (right - left)))
					}
				}
			}

			count = newWidth * newHeight * 4
		}

		return result
	}
}

extension Pixels {
	/// Takes what the system has decoded.
	init?(_ picture: wired_picture) {
		guard let bytes = picture.bytes else { return nil }

		defer { free(bytes) }

		self.init(width: Int(picture.width), height: Int(picture.height), bytes: Array(UnsafeBufferPointer(start: bytes, count: picture.size)))
	}
}
