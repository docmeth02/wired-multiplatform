import Foundation
#if WIRED_WINDOW
import SwiftUI
#endif

// Only on Apple's systems does Foundation know the language and region of the user. What is declared here comes before its own
// in the shared sources, and adds them.

extension Locale {
	#if WIRED_WINDOW
	static let user = EnvironmentValues().locale
	#else
	static let user = Locale.current
	#endif
}

final class DateFormatter: Foundation.DateFormatter {
	override init() {
		super.init()
		locale = .user
		timeZone = .current
	}

	required init?(coder: NSCoder) {
		fatalError("not used")
	}

	override class func localizedString(from date: Date, dateStyle: Style, timeStyle: Style) -> String {
		let formatter = DateFormatter()

		formatter.dateStyle = dateStyle
		formatter.timeStyle = timeStyle

		return formatter.string(from: date)
	}
}

extension Date {
	func formatted(date: FormatStyle.DateStyle, time: FormatStyle.TimeStyle) -> String {
		formatted(FormatStyle(date: date, time: time, locale: .user, timeZone: .current))
	}
}

extension Duration {
	func formatted<Style: FormatStyle>(_ style: Style) -> Style.FormatOutput where Style.FormatInput == Duration {
		style.locale(.user).format(self)
	}
}

extension BinaryInteger {
	func formatted() -> String { formatted(IntegerFormatStyle<Self>()) }

	func formatted<Style: FormatStyle>(_ style: Style) -> Style.FormatOutput where Style.FormatInput == Self {
		style.locale(.user).format(self)
	}
}

extension BinaryFloatingPoint {
	func formatted<Style: FormatStyle>(_ style: Style) -> Style.FormatOutput where Style.FormatInput == Self {
		style.locale(.user).format(self)
	}
}

extension Sequence {
	func formatted<Style: FormatStyle>(_ style: Style) -> Style.FormatOutput where Style.FormatInput == Self {
		style.locale(.user).format(self)
	}
}
