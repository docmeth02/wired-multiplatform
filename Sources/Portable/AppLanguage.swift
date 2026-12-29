import Foundation

/// See Model/AppLanguage.swift. The systems have no such setting for a single application, so it belongs to its own.
@MainActor @Observable
final class AppLanguage {
	private nonisolated static let key = "Language"

	/// The languages that the application is translated into, with that of its sources first.
	let languages = ["en", "de", "fr", "it", "ja"]
	/// The one that was chosen for this application, or `nil` for that of the system.
	private(set) var selection: String?

	@ObservationIgnored private let defaults: UserDefaults
	private let running: String?

	init(defaults: UserDefaults = .standard) {
		self.defaults = defaults
		running = defaults.string(forKey: Self.key)
		selection = running
	}

	/// What a language calls itself.
	static func name(of language: String) -> String {
		["en": "English", "de": "Deutsch", "fr": "Français", "it": "Italiano", "ja": "日本語"][language] ?? language
	}

	/// Whether the application would use another language if it started now.
	var needsRestart: Bool { selection != running }

	func select(_ language: String?) {
		selection = language
		defaults.set(language, forKey: Self.key)
	}

	/// Tells the texts which language to use, before the first of them is read.
	nonisolated static func apply(_ defaults: UserDefaults = .standard) {
		if let language = defaults.string(forKey: key) {
			setEnvironment("LANGUAGE", language)
		}
	}
}
