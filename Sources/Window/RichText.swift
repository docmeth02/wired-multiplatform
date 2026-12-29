import SwiftUI

extension Transcript {
	/// The text for a file as RTF, with the font that the user has chosen and the colors for a white background.
	@MainActor
	func richText(with look: ChatLook) -> Data {
		let size = Int((look.appearance.textSize * 2).rounded())
		let smallSize = max(size - 4, 18)
		let gray = "\\cf1 "
		var colors = ["\\red110\\green110\\blue110;", "\\red0\\green90\\blue200;"]
		var colorOfNick: [String: Int] = [:]
		var body = ""

		func name(_ nick: String) -> String {
			let color = colorOfNick[nick] ?? {
				colors.append(Avatar.colorOnPaper(of: nick).richText)
				colorOfNick[nick] = colors.count

				return colors.count
			}()

			return "{\\b\\cf\(color) \(nick.richText)}"
		}

		for entry in entries {
			body += "{\\fs\(smallSize)\(gray)[\(entry.fullDate.richText)]} "

			switch entry.content {
			case .said(let text, let nick): body += "\(name(nick)): \(text.richTextWithLinks)"
			case .action(let text, let nick): body += "\(name(nick)) {\\i\(gray)\(text.richTextWithLinks)}"
			case .event(let text): body += "{\(gray)\(text.richText)}"
			}

			body += "\\par\n"
		}

		let font = (look.appearance.fontName ?? "Arial").filter { !";{}\\".contains($0) }.richText

		return Data(("{\\rtf1\\ansi\\ansicpg1252\\uc1\\deff0{\\fonttbl{\\f0\\fnil \(font);}}\n{\\colortbl;\(colors.joined())}\n\\f0\\fs\(size)\\sa60\n"
			+ body + "}\n").utf8)
	}
}

private extension NSColor {
	var richText: String {
		let color = usingColorSpace(.sRGB) ?? self

		func value(_ component: CGFloat) -> Int { Int((min(max(component, 0), 1) * 255).rounded()) }

		return "\\red\(value(color.redComponent))\\green\(value(color.greenComponent))\\blue\(value(color.blueComponent));"
	}
}

private extension String {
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

	var richTextWithLinks: String {
		var result = ""
		var end = startIndex

		for link in TextLink.all(in: self) where link.range.lowerBound >= end {
			let address = link.url.absoluteString.filter { $0 != "\"" }.richText

			result += String(self[end..<link.range.lowerBound]).richText
			result += "{\\field{\\*\\fldinst{HYPERLINK \"\(address)\"}}{\\fldrslt{\\ul\\cf2 \(String(self[link.range]).richText)}}}"
			end = link.range.upperBound
		}

		return result + String(self[end...]).richText
	}
}
