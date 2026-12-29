import CDialogs
import SwiftUI
import UniformTypeIdentifiers

// The dialogs that the shared views open with AppKit, as far as they use them. They return with the answer here as well.

/// Asks where to save something. The kind of a file is a part of its name on these systems.
@MainActor
final class NSSavePanel {
	enum Response { case OK, cancel }

	var title = ""
	var nameFieldStringValue = ""
	var allowedContentTypes: [UTType] = []
	/// There is no place for more. The settings have what the original asks for there.
	var accessoryView: Any?
	private(set) var url: URL?

	func runModal() -> Response {
		let path = wired_dialog_choose_path(WIRED_DIALOG_SAVE, nil, name)

		defer { free(path) }

		url = path.map { URL(filePath: String(cString: $0)) }

		return url == nil ? .cancel : .OK
	}

	/// A server may have chosen the name, which must not become a path.
	private var name: String {
		let name = String(nameFieldStringValue.printableLine.map { "<>:\"/\\|?*~".contains($0) ? "-" : $0 }.drop { $0 == "." || $0 == " " })
		let ending = allowedContentTypes.first?.preferredFilenameExtension.map { "." + $0 } ?? ""
		let usual = name.isEmpty ? String(localized: "Wired Classic") : name

		return usual.lowercased().hasSuffix(ending) ? usual : usual + ending
	}
}

/// Asks for a picture, which is all that the shared views want from it.
@MainActor
final class NSOpenPanel {
	enum Response { case OK, cancel }

	var allowedContentTypes: [UTType] = []
	private(set) var url: URL?

	func beginSheetModal(for window: NSWindow, completionHandler: @escaping (Response) -> Void) {
		let path = wired_dialog_choose_path(WIRED_DIALOG_PICTURE, nil, nil)

		defer { free(path) }

		url = path.map { URL(filePath: String(cString: $0)) }
		completionHandler(url == nil ? .cancel : .OK)
	}
}

@MainActor
struct NSAlert {
	private let error: any Error

	init(error: any Error) {
		self.error = error
	}

	func runModal() {
		_ = wired_dialog_ask(error.localizedDescription, "", String(localized: "OK"), nil, false, false)
	}
}

/// The counterpart of Views/ImageWell.swift: shows an image and takes one that is dropped on it.
struct ImageWell: View {
	let image: NSImage?
	let change: (NSImage?) -> Void

	@State private var isTargeted = false

	var body: some View {
		ZStack {
			RoundedRectangle(cornerRadius: 6)
				.fill(.quaternary.opacity(0.5))

			if let image {
				Image(nsImage: image)
					.resizable()
					.scaledToFit()
					.padding(4)
			}

			RoundedRectangle(cornerRadius: 6)
				.strokeBorder(isTargeted ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator))
		}
		.accessibilityElement(children: .ignore)
		.accessibilityLabel("Banner")
		.accessibilityAddTraits(.isImage)
		.dropDestination(for: URL.self) { urls, _ in
			guard let image = urls.first.flatMap(NSImage.init(contentsOf:)) else { return false }

			change(image)

			return true
		} isTargeted: { isTargeted = $0 }
	}
}
