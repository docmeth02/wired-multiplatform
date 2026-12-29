import SwiftUI

// The counterparts of Views/Controls.swift of the Mac app, without AppKit.

/// A text setting in a form.
struct SettingsField: View {
	private let title: LocalizedStringKey
	@Binding private var text: String
	private let prompt: LocalizedStringKey?

	init(_ title: LocalizedStringKey, text: Binding<String>, prompt: LocalizedStringKey? = nil) {
		self.title = title
		_text = text
		self.prompt = prompt
	}

	var body: some View {
		TextField(title, text: $text, prompt: prompt.map { Text($0) } ?? Text(verbatim: ""))
			.accessibilityLabel(title)
	}
}

/// A path in a form. The whole one is its tooltip.
struct PathField: View {
	private let title: LocalizedStringKey
	private let label: String
	@Binding private var path: String

	init(_ title: LocalizedStringKey, label: String, path: Binding<String>) {
		self.title = title
		self.label = label
		_path = path
	}

	var body: some View {
		TextField(title, text: $path, prompt: Text(verbatim: ""))
			.accessibilityLabel(label)
			.help(path)
	}
}

extension NSImage {
	var image: Image? {
		CGImage.shown(data).map { Image(decorative: $0, scale: 1) }
	}
}

/// Shows the banner, and takes a picture that is dropped on it.
struct ImageWell: View {
	let image: NSImage?
	let change: (NSImage?) -> Void

	@State private var isTargeted = false

	var body: some View {
		ZStack {
			RoundedRectangle(cornerRadius: 6)
				.fill(isTargeted ? Color.accentColor.opacity(0.2) : Color.gray.opacity(0.12))

			image?.image
		}
		.dropDestination(for: URL.self) { urls, _ in
			guard let image = urls.first.flatMap(NSImage.init(contentsOf:)) else { return false }

			change(image)

			return true
		} isTargeted: { isTargeted = $0 }
		.accessibilityElement()
		.accessibilityLabel("Banner")
	}
}

/// A field for any category, with the usual ones in a menu.
struct CategoryBox: View {
	@Binding var text: String

	var body: some View {
		HStack(spacing: 4) {
			TextField("Category", text: $text, prompt: Text("Category"))
				.labelsHidden()
				.accessibilityLabel("Category")

			Menu {
				ForEach(ConfigModel.categories, id: \.self) { category in
					Button { text = category } label: { Text(verbatim: category) }
				}
			} label: {
				Image(systemName: "chevron.down")
			}
			.accessibilityLabel("Category")
			.fixedSize()
		}
	}
}
