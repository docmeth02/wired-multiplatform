import SwiftUI

extension Transcript {
	/// The text for a file as RTF, with the font that the user has chosen and the colors for a white background.
	@MainActor
	func richText(with look: ChatLook) throws -> Data {
		let size = Int((look.appearance.textSize * 2).rounded())
		let smallSize = max(size - 4, 18)
		let gray = "\\cf1 "
		var colors = ["\\red110\\green110\\blue110;", "\\red0\\green90\\blue200;"]
		var body = ""

		/// The number of a color in the table.
		func number(of color: NSColor) -> Int {
			let text = color.richText

			if let index = colors.firstIndex(of: text) { return index + 1 }

			colors.append(text)

			return colors.count
		}

		func name(_ nick: String) -> String {
			"{\\b\\cf\(number(of: Avatar.colorOnPaper(of: nick))) \(nick.richText)}"
		}

		func color(of text: TextColor) -> Int {
			number(of: text.shade(on: .white))
		}

		for entry in entries {
			let mark = (entry.pictures.map { " " + $0.spokenName } + (entry.isEdited ? [" " + Item.editedMark] : [])).joined()
			let end = mark.isEmpty ? "" : "{\(gray)\(mark.richText)}"

			body += "{\\fs\(smallSize)\(gray)[\(entry.fullDate.richText)]} "

			switch entry.content {
			case .said(let text, let nick): body += "\(name(nick)): \(text.richText(color))\(end)"
			case .action(let text, let nick): body += "\(name(nick)) {\\i\(gray)\(text.richText(color))}\(end)"
			case .event(let text): body += "{\(gray)\(text.richText(color))}"
			}

			body += "\\par\n"
		}

		let font = (look.appearance.fontName ?? "Arial").filter { !";{}\\".contains($0) }.richText

		return Data(("{\\rtf1\\ansi\\ansicpg1252\\uc1\\deff0{\\fonttbl{\\f0\\fnil \(font);}{\\f1\\fmodern Courier New;}}\n{\\colortbl;\(colors.joined())}\n\\f0\\fs\(size)\\sa60\n"
			+ body + "}\n").utf8)
	}
}

private extension FormattedText {
	/// The lines of quotations and lists get their marks as text, because a chat has other lines around them.
	@MainActor
	func richText(_ number: (TextColor) -> Int) -> String {
		var result = ""

		for (index, line) in lines.enumerated() {
			let look = BlockLook(line)

			result += index > 0 ? "\\line " : ""
			result += (line.quote == nil ? "" : "> ") + (look?.mark.map { "\($0) ".richText } ?? "")
			result += line.pre == nil ? richText(in: line.range, number) : "{\\f1 \(string[characters(line.range)].richText)}"
		}

		return result
	}

	private func richText(in range: Range<Int>, _ number: (TextColor) -> Int) -> String {
		var result = ""
		var end = range.lowerBound

		func text(_ range: Range<Int>) -> String { String(string[characters(range)]) }

		for part in formattedParts {
			let shown = part.range.clamped(to: range)

			guard !shown.isEmpty else { continue }

			let words = text(shown), style = part.style

			result += text(end..<shown.lowerBound).richTextWithLinks
			let look = (style.isBold ? "\\b" : "") + (style.isItalic ? "\\i" : "") + (style.isStruck ? "\\strike" : "") + (style.isCode ? "\\f1" : "")
				+ (style.color.map { "\\cf\(number($0))" } ?? "")

			// Without anything before it, the space would be a part of the text.
			result += "{" + look + (look.isEmpty ? "" : " ")
			result += style.link.map { words.richTextLink(to: $0.string) } ?? (style.isCode ? words.richText : words.richTextWithLinks)
			result += "}"
			end = shown.upperBound
		}

		return result + text(end..<range.upperBound).richTextWithLinks
	}
}

private extension NSColor {
	var richText: String {
		let color = usingColorSpace(.sRGB) ?? self

		func value(_ component: CGFloat) -> Int { Int((min(max(component, 0), 1) * 255).rounded()) }

		return "\\red\(value(color.redComponent))\\green\(value(color.greenComponent))\\blue\(value(color.blueComponent));"
	}
}

private extension StringProtocol {
	/// Everything that isn't ASCII is written as a number with a sign, and a question mark for programs that don't know them.
	var richText: String {
		var result = ""

		for unit in utf16 {
			switch unit {
			case 0x5C, 0x7B, 0x7D: result += "\\" + String(UnicodeScalar(UInt8(unit)))
			case 0x0A: result += "\\line "
			case 0x09: result += "\\tab "
			case 0x20..<0x7F: result.unicodeScalars.append(UnicodeScalar(UInt8(unit)))
			case 0..<0x20, 0x7F: break
			default: result += "\\u\(Int16(bitPattern: unit))?"
			}
		}

		return result
	}
}

private extension String {
	func richTextLink(to address: String) -> String {
		"{\\field{\\*\\fldinst{HYPERLINK \"\(address.filter { $0 != "\"" }.richText)\"}}{\\fldrslt{\\ul\\cf2 \(richText)}}}"
	}

	var richTextWithLinks: String {
		var result = ""
		var end = startIndex

		for link in TextLink.all(in: self) where link.range.lowerBound >= end {
			result += String(self[end..<link.range.lowerBound]).richText
			result += String(self[link.range]).richTextLink(to: link.url.absoluteString)
			end = link.range.upperBound
		}

		return result + String(self[end...]).richText
	}
}
