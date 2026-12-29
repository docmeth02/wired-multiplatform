import CryptoKit
import Foundation

/// What the pages show of the certificate of the server. Neither system has a function for it that needs no other library, so
/// this reads the few fields itself.
final class WCCertificate {
	private var commonName: String?
	private var algorithm: String?
	private var bits = 0
	private let digest: String

	init?(contentsOfFile path: String) {
		guard let string = (try? StoredFile.read(path)).flatMap({ String(data: $0, encoding: .utf8) }),
			let begin = string.range(of: "-----BEGIN CERTIFICATE-----"),
			let end = string.range(of: "-----END CERTIFICATE-----", range: begin.upperBound..<string.endIndex),
			let data = Data(base64Encoded: String(string[begin.upperBound..<end.lowerBound]), options: .ignoreUnknownCharacters) else { return nil }

		digest = SHA256.hash(data: data).map { String(format: "%02X", $0) }.joined(separator: ":")

		// The signed part has an optional version, then the serial number, algorithm, issuer, dates, subject and key.
		guard var file = Element.all(in: [UInt8](data)[...])?.first, file.tag == Element.sequence, let parts = file.children,
			parts.count == 3, var fields = parts[0].children else { return nil }

		file = parts[0]

		if fields.first?.tag == Element.version {
			fields.removeFirst()
		}

		guard fields.count >= 6 else { return nil }

		commonName = Self.commonName(in: fields[4])
		readKey(fields[5])
	}

	func name() -> String? { commonName }
	func keyType() -> String? { algorithm }
	func keyBits() -> UInt { UInt(bits) }
	func fingerprint() -> String! { digest }

	private static func commonName(in subject: Element) -> String? {
		for set in subject.children ?? [] {
			for attribute in set.children ?? [] {
				if let parts = attribute.children, parts.count == 2, Array(parts[0].content) == [0x55, 0x04, 0x03] {
					return String(decoding: parts[1].content, as: UTF8.self)
				}
			}
		}

		return nil
	}

	private func readKey(_ element: Element) {
		guard let parts = element.children, parts.count == 2, let kind = parts[0].children, let type = kind.first else { return }

		switch Array(type.content) {
		case [0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x01]:
			// The modulus is the first number in the bits, of which the first byte counts those that are unused.
			guard let modulus = Element.all(in: parts[1].content.dropFirst())?.first?.children?.first?.content.drop(while: { $0 == 0 }),
				let first = modulus.first else { return }

			algorithm = "RSA"
			bits = modulus.count * 8 - first.leadingZeroBitCount
		case [0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x02, 0x01]:
			let curves: [[UInt8]: Int] = [[0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x03, 0x01, 0x07]: 256, [0x2B, 0x81, 0x04, 0x00, 0x22]: 384,
				[0x2B, 0x81, 0x04, 0x00, 0x23]: 521]

			guard let size = kind.dropFirst().first.flatMap({ curves[Array($0.content)] }) else { return }

			algorithm = "EC"
			bits = size
		default:
			break
		}
	}

	/// A value in the encoding of certificates (DER).
	private struct Element {
		static let sequence: UInt8 = 0x30
		static let version: UInt8 = 0xA0

		let tag: UInt8
		let content: ArraySlice<UInt8>

		/// Those of a sequence or set.
		var children: [Element]? { tag & 0x20 != 0 ? Self.all(in: content) : nil }

		/// Returns `nil` if the bytes don't end with a value.
		static func all(in bytes: ArraySlice<UInt8>) -> [Element]? {
			var elements: [Element] = [], rest = bytes

			while let tag = rest.popFirst() {
				guard let first = rest.popFirst() else { return nil }

				var length = Int(first)

				if first & 0x80 != 0 {
					let count = Int(first & 0x7F)

					guard (1...4).contains(count), rest.count >= count else { return nil }

					length = rest.prefix(count).reduce(0) { $0 << 8 | Int($1) }
					rest.removeFirst(count)
				}

				guard rest.count >= length else { return nil }

				elements.append(Element(tag: tag, content: rest.prefix(length)))
				rest.removeFirst(length)
			}

			return elements
		}
	}
}
