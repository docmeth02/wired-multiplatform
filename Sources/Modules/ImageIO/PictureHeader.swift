import CPictures
import Foundation

/// What the beginning of a picture says about it. Nothing is decoded for that.
struct PictureHeader {
	/// The identifier of the format.
	let type: String
	/// The size before any rotation.
	let width: Int
	let height: Int
	/// How a camera was held, from 1 to 8, as in EXIF.
	private(set) var orientation = 1

	init?(_ data: Data) {
		let reader = HeaderReader(bytes: data)
		let size: (width: Int, height: Int)?

		if reader.has("\u{89}PNG", at: 0) {
			type = "public.png"
			size = reader.has("IHDR", at: 12) ? (reader.big(16, 4), reader.big(20, 4)) : nil
			orientation = reader.pngOrientation
		} else if reader.big(0, 3) == 0xFFD8FF {
			type = "public.jpeg"
			(size, orientation) = reader.jpeg
		} else if reader.has("GIF8", at: 0) {
			type = "com.compuserve.gif"
			size = (reader.little(6, 2), reader.little(8, 2))
		} else if reader.has("RIFF", at: 0), reader.has("WEBP", at: 8) {
			type = "org.webmproject.webp"
			(size, orientation) = reader.webp
		} else if reader.has("ftyp", at: 4) {
			type = "public.heic"
			(size, orientation) = reader.heic
		} else {
			let found = data.withUnsafeBytes { wired_picture_size_of($0.bindMemory(to: UInt8.self).baseAddress, $0.count) }

			type = reader.has("II*\0", at: 0) || reader.has("MM\0*", at: 0) ? "public.tiff" : reader.has("BM", at: 0) ? "com.microsoft.bmp"
				: reader.big(0, 4) == 0x100 ? "com.microsoft.ico" : "public.image"
			size = (Int(found.width), Int(found.height))
		}

		guard let size, size.width > 0, size.height > 0, size.width <= Int32.max, size.height <= Int32.max else { return nil }

		(width, height) = size
	}
}

/// Reads numbers at any place. Behind the end, there are only zeros.
private struct HeaderReader {
	private let bytes: Data

	init(bytes: Data) {
		self.bytes = bytes
	}

	private var count: Int { bytes.count }

	private subscript(position: Int) -> Int {
		position >= 0 && position < count ? Int(bytes[bytes.startIndex + position]) : 0
	}

	func big(_ position: Int, _ length: Int) -> Int {
		(0..<length).reduce(0) { $0 << 8 | self[position + $1] }
	}

	func little(_ position: Int, _ length: Int) -> Int {
		(0..<length).reduce(0) { $0 | self[position + $1] << ($1 * 8) }
	}

	func has(_ name: String, at position: Int) -> Bool {
		name.unicodeScalars.enumerated().allSatisfy { self[position + $0] == Int($1.value) }
	}

	/// The orientation in details that begin here, see the TIFF format.
	private func orientation(at start: Int, end: Int) -> Int {
		let isLittle = has("II", at: start)

		guard isLittle || has("MM", at: start) else { return 1 }

		func number(_ position: Int, _ length: Int) -> Int {
			position + length <= end ? isLittle ? little(position, length) : big(position, length) : 0
		}

		let directory = start + number(start + 4, 4)

		for index in 0..<min(number(directory, 2), 1000) where number(directory + 2 + index * 12, 2) == 0x0112 {
			let value = number(directory + 2 + index * 12 + 8, 2)

			return (1...8).contains(value) ? value : 1
		}

		return 1
	}

	var pngOrientation: Int {
		var position = 8

		while position + 8 <= count, !has("IEND", at: position + 4) {
			let length = big(position, 4)

			if has("eXIf", at: position + 4) {
				return orientation(at: position + 8, end: min(position + 8 + length, count))
			}

			position += length + 12
		}

		return 1
	}

	var jpeg: ((Int, Int)?, Int) {
		var position = 2, turn = 1

		while position + 4 <= count {
			guard self[position] == 0xFF else { return (nil, 1) }

			let marker = self[position + 1], length = big(position + 2, 2)

			switch marker {
			case 0xFF:
				position += 1
				continue
			case 0x01, 0xD0...0xD7:
				position += 2
				continue
			case 0xC0...0xC3, 0xC5...0xC7, 0xC9...0xCB, 0xCD...0xCF:
				return ((big(position + 7, 2), big(position + 5, 2)), turn)
			case 0xE1 where has("Exif\0\0", at: position + 4):
				turn = orientation(at: position + 10, end: min(position + 2 + length, count))
			case 0xD9, 0xDA:
				return (nil, 1)
			default:
				break
			}

			position += 2 + max(length, 2)
		}

		return (nil, 1)
	}

	var webp: ((Int, Int)?, Int) {
		if has("VP8 ", at: 12) {
			return ((little(26, 2) & 0x3FFF, little(28, 2) & 0x3FFF), 1)
		} else if has("VP8L", at: 12) {
			let sides = little(21, 4)

			return ((sides & 0x3FFF + 1, sides >> 14 & 0x3FFF + 1), 1)
		}

		guard has("VP8X", at: 12) else { return (nil, 1) }

		var position = 12, turn = 1

		while position + 8 <= count {
			let length = little(position + 4, 4)

			if has("EXIF", at: position) {
				// Some programs put the beginning from JPEG before it.
				let start = position + 8 + (has("Exif\0\0", at: position + 8) ? 6 : 0)

				turn = orientation(at: start, end: min(position + 8 + length, count))
			}

			position += 8 + length + length % 2
		}

		return ((little(24, 3) + 1, little(27, 3) + 1), turn)
	}

	/// The largest of the sizes, as there are also those of tiles and previews.
	var heic: ((Int, Int)?, Int) {
		var size: (width: Int, height: Int)?, turn = 1

		func read(_ start: Int, _ end: Int, depth: Int) {
			var position = start

			while position + 8 <= end {
				var length = big(position, 4), content = position + 8

				if length == 1 {
					length = big(position + 8, 8)
					content += 8
				} else if length == 0 {
					length = end - position
				}

				guard length >= content - position, length <= end - position else { return }

				if has("meta", at: position + 4), depth == 0 {
					read(content + 4, position + length, depth: 1)
				} else if has("iprp", at: position + 4) || has("ipco", at: position + 4), depth < 3 {
					read(content, position + length, depth: depth + 1)
				} else if has("ispe", at: position + 4) {
					let found = (width: big(content + 4, 4), height: big(content + 8, 4))

					if found.width.multipliedReportingOverflow(by: found.height).partialValue > (size.map { $0.width * $0.height } ?? 0) {
						size = found
					}
				} else if has("irot", at: position + 4) {
					// Quarters to the left.
					turn = [1, 8, 3, 6][self[content] & 3]
				}

				position += length
			}
		}

		read(0, count, depth: 0)

		return (size, turn)
	}
}
