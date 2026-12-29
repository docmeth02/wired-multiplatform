import Foundation

/// "2.0-preview1", "2.0-beta3", "2.0" or "2.0.1", in the order in which they come out.
struct Version: Comparable, Sendable {
	private enum Stage: Int {
		case preview, beta, final
	}

	private let numbers: [Int]
	private let stage: Stage
	private let stageNumber: Int
	let text: String

	/// Nil for what isn't a version. The "v" of a tag is left out.
	init?(_ text: String) {
		guard let match = text.wholeMatch(of: /v?(\d{1,4}(?:\.\d{1,4}){1,3})(?:-(preview|beta)(\d{1,4}))?/) else { return nil }

		let numbers = match.1.split(separator: ".").compactMap { Int($0) }

		// 2.0 and 2.0.0 are the same.
		self.numbers = numbers + Array(repeating: 0, count: 4 - numbers.count)
		stage = match.2.map { $0 == "preview" ? .preview : .beta } ?? .final
		stageNumber = match.3.flatMap { Int($0) } ?? 0
		self.text = text.hasPrefix("v") ? String(text.dropFirst()) : text
	}

	private var order: [Int] { numbers + [stage.rawValue, stageNumber] }

	static func == (a: Self, b: Self) -> Bool { a.order == b.order }
	static func < (a: Self, b: Self) -> Bool { a.order.lexicographicallyPrecedes(b.order) }
}
