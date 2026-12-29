import Foundation

// What the model takes from the views and from macOS. These are only as large as the model needs them.

/// See Model/Announcer.swift. A port would tell the screen reader of the system.
@MainActor
final class Announcer {
	enum Priority {
		case low, medium, high
	}

	func add(_ line: String) {}
	static func announce(_ text: String, priority: Priority = .medium) {}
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
	enum Page { case general, profile, bookmarks }
}

/// The names are beside the views.
extension Right {
	var title: String { rawValue }
}

extension LinkAddress {
	var shownString: String { string }
}

/// See Views/TextFormatter.swift.
@MainActor
final class FormattingFocus {}
#endif

/// What is shown in windows of their own, see Views/Previews.swift.
@MainActor
final class Previews {
	struct Preview: Identifiable {
		enum Content {
			/// A file, whose folder is removed when the window closes.
			case file(URL, PreviewKind)
			case picture(Picture, ShownPicture, isPrivate: Bool, Settings)
		}

		let id = UUID()
		let content: Content
		let session: Session.ID

		var title: String {
			switch content {
			case .file(let url, _): url.lastPathComponent
			case .picture(let picture, _, _, _): picture.name
			}
		}
	}

	/// What opens and closes the window for a preview.
	var openWindow: (Preview.ID) -> Void = { _ in }
	var closeWindow: (Preview.ID) -> Void = { _ in }

	private var previews: [Preview] = []

	subscript(id: Preview.ID) -> Preview? { previews.first { $0.id == id } }

	func show(_ url: URL, as kind: PreviewKind, of session: Session.ID) {
		show(Preview(content: .file(url, kind), session: session))
	}

	func show(_ picture: Picture, _ shown: ShownPicture, isPrivate: Bool, settings: Settings, of session: Session.ID) {
		show(Preview(content: .picture(picture, shown, isPrivate: isPrivate, settings), session: session))
	}

	private func show(_ preview: Preview) {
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

		if case .file(let url, _) = previews.remove(at: index).content {
			Transfers.removePreview(in: url.deletingLastPathComponent())
		}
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
