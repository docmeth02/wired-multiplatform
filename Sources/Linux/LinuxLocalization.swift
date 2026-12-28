import Foundation

/// A text with its key as Xcode writes it into the catalogue, such as "Connected to %@".
struct LocalizedText: ExpressibleByStringInterpolation {
	struct StringInterpolation: StringInterpolationProtocol {
		var key = ""
		var values: [String] = []
		var count: Int?

		init(literalCapacity: Int, interpolationCount: Int) {}

		mutating func appendLiteral(_ literal: String) {
			key += literal.replacing("%", with: "%%")
		}

		mutating func appendInterpolation<Value>(_ value: Value) {
			switch value {
			case let number as any BinaryInteger:
				key += number is UInt || number is UInt64 ? "%llu" : "%lld"
				count = count ?? Int(clamping: number)
			case is Double: key += "%lf"
			default: key += "%@"
			}

			values.append(String(describing: value))
		}
	}

	var key: String
	var values: [String] = []
	var count: Int?

	init(stringLiteral value: String) {
		key = value
	}

	init(stringInterpolation: StringInterpolation) {
		key = stringInterpolation.key
		values = stringInterpolation.values
		count = stringInterpolation.count
	}
}

/// Reads the catalogue of the Mac app itself. A real port would convert it when it is built.
enum Texts {
	private nonisolated(unsafe) static let strings: [String: Any] = {
		guard let path = ProcessInfo.processInfo.environment["WIRED_TEXTS"], let data = FileManager.default.contents(atPath: path),
			let catalogue = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }

		return catalogue["strings"] as? [String: Any] ?? [:]
	}()

	private static let language = String((ProcessInfo.processInfo.environment["LANG"] ?? "en").prefix(2))

	static func string(_ text: LocalizedText) -> String {
		let format = translation(of: text) ?? text.key
		var result = ""
		var rest = Substring(format)
		var next = 0

		while let start = rest.firstIndex(of: "%") {
			result += rest[..<start]
			rest = rest[rest.index(after: start)...]

			if rest.first == "%" {
				result += "%"
				rest = rest.dropFirst()
				continue
			}

			var index = next

			if let dollar = rest.firstIndex(of: "$"), let position = Int(rest[..<dollar]) {
				index = position - 1
				rest = rest[rest.index(after: dollar)...]
			} else {
				next += 1
			}

			for specifier in ["@", "lld", "llu", "lf"] where rest.hasPrefix(specifier) {
				rest = rest.dropFirst(specifier.count)
				break
			}

			result += text.values.indices.contains(index) ? text.values[index] : ""
		}

		return result + rest
	}

	private static func translation(of text: LocalizedText) -> String? {
		guard let entry = strings[text.key] as? [String: Any], let languages = entry["localizations"] as? [String: Any],
			let localization = languages[language] as? [String: Any] else { return nil }

		if let unit = localization["stringUnit"] as? [String: Any] { return unit["value"] as? String }

		let plural = (localization["variations"] as? [String: Any])?["plural"] as? [String: Any]
		let form = plural?[text.count == 1 ? "one" : "other"] ?? plural?["other"]

		return ((form as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String
	}
}

extension String {
	init(localized text: LocalizedText) {
		self = Texts.string(text)
	}
}
