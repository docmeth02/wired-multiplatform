import Foundation

/// What the beginning of a picture says about it. Nothing is decoded for that, and the decoders of the system never see another format:
/// some of them need all of the memory for a file of a few bytes, and tell the size only after that.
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
		} else if reader.has("II*\0", at: 0) || reader.has("MM\0*", at: 0) {
			type = "public.tiff"
			size = reader.tiff
			orientation = reader.orientation(at: 0, end: data.count)
		} else if reader.has("BM", at: 0) {
			type = "com.microsoft.bmp"
			size = reader.bitmap(at: 14)
		} else if reader.big(0, 4) == 0x100 {
			type = "com.microsoft.ico"
			size = reader.ico
		} else {
			return nil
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

	/// The first number of an entry in the first directory of what begins here, see the TIFF format.
	private func entry(_ tag: Int, at start: Int, end: Int) -> Int? {
		let isLittle = has("II", at: start)

		guard isLittle || has("MM", at: start) else { return nil }

		func number(_ position: Int, _ length: Int) -> Int {
			position + length <= end ? isLittle ? little(position, length) : big(position, length) : 0
		}

		let directory = start + number(start + 4, 4)

		// A short file could ask for many entries that it doesn't have.
		for index in 0..<min(number(directory, 2), max(end - directory, 0) / 12) {
			let position = directory + 2 + index * 12

			if number(position, 2) == tag {
				return number(position + 8, number(position + 2, 2) == 4 ? 4 : 2)
			}
		}

		return nil
	}

	func orientation(at start: Int, end: Int) -> Int {
		entry(0x0112, at: start, end: end).flatMap { (1...8).contains($0) ? $0 : nil } ?? 1
	}

	var tiff: (Int, Int)? {
		guard let width = entry(0x0100, at: 0, end: count), let height = entry(0x0101, at: 0, end: count) else { return nil }

		return (width, height)
	}

	/// The lines can also be stored from the top, which a height below zero tells.
	func bitmap(at position: Int) -> (width: Int, height: Int)? {
		switch little(position, 4) {
		case 12: (little(position + 4, 2), little(position + 6, 2))
		case 40...: (little(position + 4, 4), Int(Int32(truncatingIfNeeded: little(position + 8, 4)).magnitude))
		default: nil
		}
	}

	/// The largest sides, by the images themselves: what the list says about them can be wrong.
	var ico: (Int, Int)? {
		var size = (width: 0, height: 0)

		for index in 0..<little(4, 2) {
			let position = little(6 + index * 16 + 12, 4)
			let isPNG = has("\u{89}PNG", at: position)

			// A bitmap is followed by its mask, which counts as well.
			guard let image = isPNG ? (big(position + 16, 4), big(position + 20, 4)) : bitmap(at: position).map({ ($0.width, $0.height / 2) }) else { return nil }

			size = (max(size.width, image.0), max(size.height, image.1))
		}

		return size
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
			// Decoders look for the next marker behind such ones, and could find another size there.
			case 0x00, 0xD8, 0xD9, 0xDA:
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
