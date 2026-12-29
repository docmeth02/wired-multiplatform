import Foundation

// What the model takes from the views and from macOS. These are only as large as the model needs them.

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

/// The files that are shown in windows of their own, see Views/Previews.swift.
@MainActor
final class Previews {
	struct Preview: Identifiable {
		let id = UUID()
		let url: URL
		let kind: PreviewKind
		let session: Session.ID
	}

	/// What opens and closes the window for a preview.
	var openWindow: (Preview.ID) -> Void = { _ in }
	var closeWindow: (Preview.ID) -> Void = { _ in }

	private var previews: [Preview] = []

	subscript(id: Preview.ID) -> Preview? { previews.first { $0.id == id } }

	/// Shows a file, whose folder is removed when the window closes.
	func show(_ url: URL, as kind: PreviewKind, of session: Session.ID) {
		let preview = Preview(url: url, kind: kind, session: session)

		previews.append(preview)
		openWindow(preview.id)
	}

	func close(of session: Session.ID) {
		previews.filter { $0.session == session }.forEach(close)
	}

	func closeAll() {
		previews.forEach(close)
	}

	func didClose(_ id: Preview.ID) {
		guard let index = previews.firstIndex(where: { $0.id == id }) else { return }

		Transfers.removePreview(in: previews.remove(at: index).url.deletingLastPathComponent())
	}

	private func close(_ preview: Preview) {
		closeWindow(preview.id)
		didClose(preview.id)
	}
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
