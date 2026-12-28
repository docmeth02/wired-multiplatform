import Foundation

// What the model takes from the views and from macOS. These are only as large as the model needs them.

/// See Views/TranscriptView.swift.
@MainActor
final class TranscriptController {
	var isAtEnd = true

	init(didReachEnd: @escaping () -> Void) {}

	func scrollToEnd() {}
}

/// See Model/Announcer.swift. A port would tell the screen reader of the system.
@MainActor
final class Announcer {
	func add(_ line: String) {}
}

struct OldBookmark: Equatable, Sendable {
	var bookmark: Bookmark
}

/// Wired Classic only exists for macOS.
protocol OldClient: Sendable {
	func preferences() -> [String: Any]
	func password(for bookmark: OldBookmark) async throws -> String?
}

#if !WIRED_WINDOW
enum SettingsView {
	enum Page { case profile }
}
#endif

@MainActor
final class Previews {
	func show<Preview, Kind>(_ preview: Preview, as kind: Kind, of session: Session.ID) {}
	func close(of session: Session.ID) {}
	func closeAll() {}
}

struct OldSettings {
	enum Part: CaseIterable {
		case settings, bookmarks, trackers, certificates, passwords
	}

	let bookmarks: [OldBookmark] = []
	let trackers: [TrackerBookmark] = []
	let certificates: [ServerAddress: String] = [:]

	init?(_ preferences: [String: Any]?) { nil }

	@MainActor func apply(to settings: Settings) {}
}
