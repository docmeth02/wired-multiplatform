import Foundation

// What the shared sources use of Apple's module with this name: reading and judging the numbers of addresses.

public struct IPv4Address: Hashable, Sendable {
	public let rawValue: Data

	public init?(_ data: Data) {
		guard data.count == 4 else { return nil }

		rawValue = Data(data)
	}
}

public struct IPv6Address: Hashable, Sendable {
	public let rawValue: Data

	private init(_ bytes: [UInt8]) {
		rawValue = Data(bytes)
	}

	/// Reads an address without brackets. What is behind a "%" is ignored.
	public init?(_ text: String) {
		let parts = text.split(separator: "%", omittingEmptySubsequences: false)
		let halves = (parts.first ?? "").components(separatedBy: "::")

		guard parts.count <= 2, halves.count <= 2, let start = Self.bytes(of: halves[0], isLast: halves.count == 1) else { return nil }

		guard halves.count == 2 else {
			guard start.count == 16 else { return nil }

			self.init(start)

			return
		}

		// The two colons stand for at least one group.
		guard let end = Self.bytes(of: halves[1], isLast: true), start.count + end.count <= 14 else { return nil }

		self.init(start + [UInt8](repeating: 0, count: 16 - start.count - end.count) + end)
	}

	/// The last group can be an IPv4 address.
	private static func bytes(of text: String, isLast: Bool) -> [UInt8]? {
		guard !text.isEmpty else { return [] }

		let groups = text.split(separator: ":", omittingEmptySubsequences: false)
		var bytes: [UInt8] = []

		for (index, group) in groups.enumerated() {
			if isLast, index == groups.count - 1, group.contains(".") {
				let numbers = group.split(separator: ".", omittingEmptySubsequences: false)
				let values = numbers.compactMap { $0.utf8.allSatisfy { (48...57).contains($0) } && $0.utf8.count <= 3 ? UInt8($0) : nil }

				guard numbers.count == 4, values.count == 4 else { return nil }

				bytes += values
			} else {
				guard (1...4).contains(group.utf8.count), group.utf8.allSatisfy({ Character(UnicodeScalar($0)).isHexDigit }),
					let value = UInt16(group, radix: 16) else { return nil }

				bytes += [UInt8(value >> 8), UInt8(value & 0xFF)]
			}
		}

		return bytes
	}

	private var bytes: [UInt8] { Array(rawValue) }

	public var isAny: Bool { bytes.allSatisfy { $0 == 0 } }
	public var isLoopback: Bool { bytes.dropLast().allSatisfy { $0 == 0 } && bytes[15] == 1 }
	public var isLinkLocal: Bool { bytes[0] == 0xFE && bytes[1] & 0xC0 == 0x80 }
	public var isUniqueLocal: Bool { bytes[0] & 0xFE == 0xFC }

	/// The IPv4 address that this one stands for, in the usual or the older form.
	public var asIPv4: IPv4Address? {
		let isMapped = bytes[..<10].allSatisfy { $0 == 0 } && bytes[10] == 0xFF && bytes[11] == 0xFF
		let isCompatible = bytes[..<12].allSatisfy { $0 == 0 } && !isAny && !isLoopback

		return isMapped || isCompatible ? IPv4Address(rawValue.suffix(4)) : nil
	}
}
