import SwiftUI

/// Opens the windows with previews.
struct PreviewWindows: ViewModifier {
	static let id = "preview"

	let previews: Previews

	@Environment(\.openWindow) private var openWindow
	@Environment(\.dismissWindow) private var dismissWindow

	func body(content: Content) -> some View {
		content.onAppear {
			previews.openWindow = { openWindow(id: Self.id, value: $0) }
			previews.closeWindow = { dismissWindow(id: Self.id, value: $0) }
		}
	}
}

/// The counterpart of the one in Views/Previews.swift. Nothing in it loads anything from the network.
struct PreviewView: View {
	private enum Content {
		case text(String)
		case image(CGImage)
		case none
	}

	let previews: Previews
	let id: Previews.Preview.ID?

	#if os(Windows)
	private static let textMargin: CGFloat = 16
	#else
	/// The text has a margin of its own.
	private static let textMargin: CGFloat = 0
	#endif

	@State private var content: Content?
	/// Only what has the focus hears Escape.
	@FocusState private var hasFocus: Bool
	@Environment(\.dismiss) private var dismiss

	var body: some View {
		let preview = id.flatMap { previews[$0] }
		let title = preview?.title ?? ""

		// The name of the file is the title of the page.
		NavigationStack {
			Group {
				if case .picture(let picture, let shown, let isPrivate, let settings) = preview?.content {
					PictureViewer(picture: picture, shown: shown, isPrivate: isPrivate, settings: settings)
				} else {
					page(named: title)
				}
			}
			.frame(maxWidth: .infinity, maxHeight: .infinity)
			.navigationTitle(Text(verbatim: title))
		}
		.onExitCommand { dismiss() }
		.task {
			guard case .file(let url, let kind) = preview?.content else {
				content = Content.none

				return
			}

			content = await Self.load(url, as: kind)
			hasFocus = true

			// It may have been closed while the file was read, and Windows removes no open file.
			if let preview, previews[preview.id] == nil {
				Transfers.removePreview(in: url.deletingLastPathComponent())
			}
		}
		.onDisappear {
			if let id {
				previews.didClose(id)
			}
		}
	}

	@ViewBuilder private func page(named name: String) -> some View {
		switch content {
		case .text(let text):
			TextEditor(text: .constant(text))
				.font(.system(size: 13, design: .monospaced))
				.textEditorStyle(.plain)
				.padding(.leading, Self.textMargin)
				.focused($hasFocus)
				.accessibilityLabel("Preview")
		case .image(let image):
			Image(decorative: image, scale: 1)
				.resizable()
				.scaledToFit()
				.frame(maxWidth: CGFloat(image.width), maxHeight: CGFloat(image.height))
				.focusable()
				.focused($hasFocus)
				.accessibilityLabel(name)
		case .some(.none):
			Text("This file can't be shown.")
				.foregroundStyle(.secondary)
				.focusable()
				.focused($hasFocus)
		case nil:
			LoadingView()
		}
	}

	/// Not on the main actor, because a large file takes some time.
	private nonisolated static func load(_ url: URL, as kind: PreviewKind) async -> Content {
		guard let data = try? Data(contentsOf: url) else { return .none }

		return switch kind {
		case .text: .text(text(of: data).printableText)
		case .dosText: .text(data.dosText.printableText)
		case .image: CGImage.shown(data).map(Content.image) ?? .none
		case .richText, .document: .none
		}
	}

	private nonisolated static func text(of data: Data) -> String {
		String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1252) ?? String(decoding: data.map(UInt16.init), as: UTF16.self)
	}
}

extension RemoteFile {
	/// There is nothing here yet that reads the others.
	var canBePreviewed: Bool {
		switch PreviewKind(self) {
		case .text, .dosText: true
		case .image: !["heic", "webp"].contains(fileExtension)
		case .richText, .document, nil: false
		}
	}
}

private extension Data {
	/// The second half of code page 437, in which "nfo" files have their pictures.
	private static let dosCharacters = Array(("ÇüéâäàåçêëèïîìÄÅÉæÆôöòûùÿÖÜ¢£¥₧ƒáíóúñÑªº¿⌐¬½¼¡«»░▒▓│┤╡╢╖╕╣║╗╝╜╛┐└┴┬├─┼╞╟╚╔╩╦╠═╬╧╨╤╥╙╘╒╓╫╪┘┌█▄▌▐▀"
		+ "αßΓπΣσµτΦΘΩδ∞φε∩≡±≥≤⌠⌡÷≈°∙·√ⁿ²■\u{A0}").unicodeScalars)

	var dosText: String {
		var text = String.UnicodeScalarView()

		text.append(contentsOf: map { $0 < 128 ? Unicode.Scalar($0) : Self.dosCharacters[Int($0) - 128] })

		return String(text)
	}
}
