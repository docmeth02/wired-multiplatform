import Foundation

/// A message of DNS, with as much of it as the search for servers on the local network needs. Anybody there can send one.
struct NameMessage {
	enum RecordType: UInt16 {
		case address = 1, pointer = 12, service = 33
	}

	/// The labels are not joined, because the name of a server can have dots in it.
	typealias Name = [String]

	enum Value: Equatable {
		case address(String)
		case pointer(Name)
		case service(host: Name, port: Int)
	}

	struct Record: Equatable {
		var name: Name
		var value: Value
	}

	private static let headerLength = 12
	private static let maximumRecords = 200
	private static let maximumNameLength = 255
	private static let maximumLabelLength = 63
	private static let internet: UInt16 = 1

	var records: [Record] = []

	static func question(_ name: Name, _ type: RecordType) -> Data? {
		var data = Data([0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0])

		for label in name {
			guard (1...maximumLabelLength).contains(label.utf8.count) else { return nil }

			data.append(UInt8(label.utf8.count))
			data.append(contentsOf: label.utf8)
		}

		data.append(0)
		data.append(contentsOf: [type.rawValue, internet].flatMap { [UInt8($0 >> 8), UInt8($0 & 0xFF)] })

		return data
	}

	/// The answers of a message. Nil if it is a question or damaged.
	init?(_ data: Data) {
		var reader = Reader(bytes: Array(data))

		guard let header = reader.bytes(Self.headerLength), header[2] & 0x80 != 0 else { return nil }

		let counts = (2..<6).map { Int(header[2 * $0]) << 8 | Int(header[2 * $0 + 1]) }
		let recordCount = counts[1] + counts[2] + counts[3]

		guard counts[0] + recordCount <= Self.maximumRecords else { return nil }

		for _ in 0..<counts[0] {
			guard reader.name() != nil, reader.bytes(4) != nil else { return nil }
		}

		for _ in 0..<recordCount {
			guard let name = reader.name(), let type = reader.number(), reader.number() != nil, reader.bytes(4) != nil,
				let length = reader.number(), let end = reader.position(after: Int(length)) else { return nil }

			// Nothing may be read from the next record.
			if let value = reader.value(of: type, length: Int(length)), reader.position <= end {
				records.append(Record(name: name, value: value))
			}

			reader.position = end
		}
	}

	private struct Reader {
		let bytes: [UInt8]
		var position = 0

		func position(after count: Int) -> Int? {
			position + count <= bytes.count ? position + count : nil
		}

		mutating func bytes(_ count: Int) -> ArraySlice<UInt8>? {
			guard let end = position(after: count) else { return nil }

			defer { position = end }

			// The indices of a header start with 0, because it is the first that is read.
			return bytes[position..<end]
		}

		mutating func number() -> UInt16? {
			bytes(2).map { UInt16($0.first!) << 8 | UInt16($0.last!) }
		}

		mutating func name() -> Name? {
			var name: Name = []
			var length = 0
			/// Where to go on after the first reference.
			var next: Int?

			while let size = bytes(1)?.first {
				if size == 0 {
					position = next ?? position

					return name
				} else if size & 0xC0 == 0xC0 {
					let start = position - 1

					guard let low = bytes(1)?.first else { return nil }

					let target = Int(size & 0x3F) << 8 | Int(low)

					// References that only go back come to an end.
					guard target < start else { return nil }

					next = next ?? position
					position = target
				} else {
					length += Int(size) + 1

					guard Int(size) <= maximumLabelLength, length < maximumNameLength, let label = bytes(Int(size)) else { return nil }

					name.append(String(decoding: label, as: UTF8.self))
				}
			}

			return nil
		}

		mutating func value(of type: UInt16, length: Int) -> Value? {
			switch RecordType(rawValue: type) {
			case .address where length == 4: bytes(4).map { .address($0.map(String.init).joined(separator: ".")) }
			case .pointer: name().map { .pointer($0) }
			case .service: bytes(4).flatMap { _ in number() }.flatMap { port in name().map { .service(host: $0, port: Int(port)) } }
			default: nil
			}
		}
	}
}

extension NameMessage.Name {
	/// Case doesn't matter in names of DNS.
	func isSame(as other: Self) -> Bool {
		count == other.count && zip(self, other).allSatisfy { $0.lowercased() == $1.lowercased() }
	}
}
