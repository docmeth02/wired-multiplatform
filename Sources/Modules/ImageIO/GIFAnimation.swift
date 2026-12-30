import Foundation

/// Decodes the frames of a GIF one after the other. The file can be damaged in any way.
final class GIFAnimation {
	struct Frame {
		/// How long it is shown, in seconds.
		var delay = 0.0
		fileprivate var left = 0, top = 0, width = 0, height = 0
		fileprivate var isInterlaced = false
		fileprivate var transparentColor: Int?
		/// What happens to its part of the picture before the next one.
		fileprivate var disposal = 0
		fileprivate var colors = 0..<0
		/// Where the compressed pixels begin.
		fileprivate var start = 0
	}

	/// A longer animation is cut off.
	private static let maximumFrames = 10_000
	/// A frame can claim to be much larger than the picture, and few bytes are enough for all of its pixels.
	private static let maximumFrameArea = 2_500_000

	let frames: [Frame]
	private let data: [UInt8]
	private var canvas: Pixels
	/// The canvas as it was before a frame that is taken away again.
	private var savedCanvas: Pixels?
	private var nextIndex = 0
	/// Whether somebody has seen more than the first frame.
	private(set) var isPlaying = false

	init?(_ data: Data) {
		var reader = Reader(bytes: [UInt8](data), position: 6)

		guard let width = reader.number(), let height = reader.number(), width > 0, height > 0, let flags = reader.byte() else { return nil }

		reader.position += 2

		let globalColors = reader.colors(flags)
		var frames: [Frame] = []
		var next = Frame()

		reading: while frames.count < Self.maximumFrames, let kind = reader.byte() {
			switch kind {
			case 0x21:
				let label = reader.byte()

				if label == 0xF9, reader.position + 5 < reader.bytes.count {
					let flags = Int(reader.bytes[reader.position + 1])

					next.disposal = flags >> 2 & 7
					next.delay = Double(Int(reader.bytes[reader.position + 2]) | Int(reader.bytes[reader.position + 3]) << 8) / 100
					next.transparentColor = flags & 1 == 0 ? nil : Int(reader.bytes[reader.position + 4])
				}

				reader.skipBlocks()

			case 0x2C:
				guard let left = reader.number(), let top = reader.number(), let width = reader.number(), let height = reader.number(),
					let flags = reader.byte() else { break reading }

				(next.left, next.top, next.width, next.height) = (left, top, width, height)
				next.isInterlaced = flags & 0x40 != 0
				next.colors = flags & 0x80 == 0 ? globalColors : reader.colors(flags)
				next.start = reader.position
				reader.position += 1
				reader.skipBlocks()
				frames.append(next)
				next = Frame()

			default:
				break reading
			}
		}

		guard !frames.isEmpty else { return nil }

		self.frames = frames
		self.data = reader.bytes
		canvas = Pixels(width: width, height: height, bytes: [UInt8](repeating: 0, count: width * height * 4))
	}

	/// This is fast for the frame after the last one.
	func image(at index: Int) -> Pixels? {
		guard frames.indices.contains(index) else { return nil }

		isPlaying = isPlaying || index > 0

		if index < nextIndex - 1 {
			clear(0, 0, canvas.width, canvas.height)
			savedCanvas = nil
			nextIndex = 0
		}

		while nextIndex <= index {
			if nextIndex > 0 {
				dispose(frames[nextIndex - 1])
			}

			savedCanvas = frames[nextIndex].disposal == 3 ? canvas : nil
			draw(frames[nextIndex])
			nextIndex += 1
		}

		return canvas
	}

	private func dispose(_ frame: Frame) {
		if let savedCanvas {
			canvas = savedCanvas
		} else if frame.disposal == 2 {
			clear(frame.left, frame.top, frame.width, frame.height)
		}
	}

	private func clear(_ left: Int, _ top: Int, _ width: Int, _ height: Int) {
		let end = min(left + width, canvas.width)

		guard left < end else { return }

		for line in top..<max(min(top + height, canvas.height), top) {
			for position in (line * canvas.width + left) * 4..<(line * canvas.width + end) * 4 {
				canvas.bytes[position] = 0
			}
		}
	}

	/// Writes the pixels as they come. Those that are missing in a damaged file stay as they were.
	private func draw(_ frame: Frame) {
		guard frame.width > 0, frame.height > 0, frame.width * frame.height <= Self.maximumFrameArea, frame.start < data.count else { return }

		let canvasWidth = canvas.width, canvasHeight = canvas.height
		let transparentColor = frame.transparentColor ?? -1, colors = frame.colors.count / 3
		var column = 0, line = 0, pass = 0

		canvas.bytes.withUnsafeMutableBufferPointer { canvas in
			data.withUnsafeBufferPointer { data in
				Self.decode(data, from: frame.start) { color in
					let x = frame.left + column, y = frame.top + line

					if color != transparentColor, color < colors, x < canvasWidth, y < canvasHeight {
						let position = (y * canvasWidth + x) * 4, source = frame.colors.lowerBound + color * 3

						canvas[position] = data[source]
						canvas[position + 1] = data[source + 1]
						canvas[position + 2] = data[source + 2]
						canvas[position + 3] = 255
					}

					column += 1

					guard column == frame.width else { return true }

					column = 0

					guard frame.isInterlaced else {
						line += 1

						return line < frame.height
					}

					// First every eighth line, then those between them.
					line += pass == 0 ? 8 : 16 >> pass

					while line >= frame.height, pass < 3 {
						pass += 1
						line = 8 >> pass
					}

					return line < frame.height
				}
			}
		}
	}

	/// The colors of compressed pixels, until there are no more or `write` returns `false`.
	private static func decode(_ data: UnsafeBufferPointer<UInt8>, from start: Int, write: (Int) -> Bool) {
		let codeSize = Int(data[start])

		guard (1...11).contains(codeSize) else { return }

		let clearCode = 1 << codeSize, endCode = clearCode + 1, capacity = 4096

		// Each code stands for the pixels of an earlier one and one more.
		withUnsafeTemporaryAllocation(of: UInt16.self, capacity: capacity) { prefixes in
			withUnsafeTemporaryAllocation(of: UInt8.self, capacity: capacity * 2 + 1) { bytes in
				let suffixes = UnsafeMutableBufferPointer(rebasing: bytes[..<capacity]), stack = UnsafeMutableBufferPointer(rebasing: bytes[capacity...])
				var position = start + 1, blockEnd = start + 1
				var bits = 0, bitCount = 0
				var width = codeSize + 1, count = clearCode + 2
				var previous = -1, first: UInt8 = 0

				while true {
					while bitCount < width {
						if position == blockEnd {
							guard position < data.count, data[position] > 0 else { return }

							blockEnd = min(position + 1 + Int(data[position]), data.count)
							position += 1

							guard position < blockEnd else { return }
						}

						bits |= Int(data[position]) << bitCount
						bitCount += 8
						position += 1
					}

					let code = bits & (1 << width - 1)

					bits >>= width
					bitCount -= width

					if code == clearCode {
						width = codeSize + 1
						count = clearCode + 2
						previous = -1
						continue
					}

					// A code can be the one that comes next, which begins and ends with the same pixel.
					guard code != endCode, code < count || code == count && previous >= 0 && count < capacity else { return }

					var depth = 0, current = code

					if code == count {
						stack[0] = first
						depth = 1
						current = previous
					}

					while current > endCode {
						stack[depth] = suffixes[current]
						depth += 1
						current = Int(prefixes[current])
					}

					first = UInt8(truncatingIfNeeded: current)
					stack[depth] = first

					if previous >= 0, count < capacity {
						prefixes[count] = UInt16(previous)
						suffixes[count] = first
						count += 1

						if count == 1 << width, width < 12 {
							width += 1
						}
					}

					previous = code

					for index in stride(from: depth, through: 0, by: -1) {
						guard write(Int(stack[index])) else { return }
					}
				}
			}
		}
	}

	private struct Reader {
		let bytes: [UInt8]
		var position: Int

		mutating func byte() -> UInt8? {
			guard position < bytes.count else { return nil }

			position += 1

			return bytes[position - 1]
		}

		mutating func number() -> Int? {
			guard let low = byte(), let high = byte() else { return nil }

			return Int(low) | Int(high) << 8
		}

		/// The place of the table that the flags announce.
		mutating func colors(_ flags: UInt8) -> Range<Int> {
			let count = flags & 0x80 == 0 ? 0 : 3 << (Int(flags & 7) + 1)

			guard position + count <= bytes.count else {
				position = bytes.count

				return 0..<0
			}

			position += count

			return position - count..<position
		}

		mutating func skipBlocks() {
			while let length = byte(), length > 0 {
				position += Int(length)
			}
		}
	}
}
