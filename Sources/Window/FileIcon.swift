import SwiftUI

/// The counterpart of Views/FileIcon.swift, with a symbol instead of the picture that the system has for a type.
struct FileIcon: View {
	private let image: NSImage
	private let size: CGFloat

	init(_ image: NSImage, size: CGFloat) {
		self.image = image
		self.size = size
	}

	var body: some View {
		Image(nsImage: image)
			.font(.system(size: size * 0.8))
			.foregroundStyle(isFolder ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
			.frame(width: size, height: size)
			.accessibilityHidden(true)
	}

	private var isFolder: Bool {
		image.systemSymbolName.map { $0.hasPrefix("folder") || $0.hasPrefix("tray") } ?? false
	}
}

@MainActor
extension NSImage {
	/// Of a type of its own, because `init(named:)` looks for the picture of a file.
	struct MultipleDocuments {}

	static let multipleDocumentsName = MultipleDocuments()

	convenience init?(named name: MultipleDocuments) {
		self.init(systemSymbolName: "doc.on.doc", accessibilityDescription: nil)
	}

	private static var symbols: [String: NSImage] = [:]
	private static let symbolNames: [(name: String, extensions: Set<String>)] = [
		("photo", ["bmp", "gif", "heic", "icns", "ico", "jpeg", "jpg", "pict", "png", "psd", "svg", "tif", "tiff", "webp"]),
		("music.note", ["aac", "aif", "aiff", "ape", "flac", "m3u", "m4a", "mid", "midi", "mod", "mp3", "ogg", "opus", "wav", "wma"]),
		("film", ["3gp", "avi", "flv", "m2ts", "m4v", "mkv", "mov", "mp4", "mpeg", "mpg", "ts", "vob", "webm", "wmv"]),
		("archivebox", ["7z", "bz2", "deb", "gz", "hqx", "pkg", "rar", "rpm", "sit", "sitx", "tar", "tbz", "tgz", "txz", "xz", "zip", "zst"]),
		("opticaldisc", ["bin", "ccd", "cdr", "cue", "dmg", "img", "iso", "mds", "nrg", "toast"]),
		("doc.text", ["asc", "csv", "doc", "docx", "htm", "html", "log", "md", "nfo", "odt", "pages", "pdf", "rtf", "txt", "xml"]),
	]

	/// The symbol for a kind of file, and for the type that its name tells.
	static func icon(for kind: RemoteFile.Kind, path: String) -> NSImage {
		switch kind {
		case .file: symbol(ofFile: (path as NSString).pathExtension.lowercased())
		case .folder: symbol("folder")
		case .uploads: symbol("folder.badge.plus")
		case .dropBox: symbol("tray.and.arrow.down")
		}
	}

	private static func symbol(ofFile pathExtension: String) -> NSImage {
		symbol(symbolNames.first { $0.extensions.contains(pathExtension) }?.name ?? "doc")
	}

	private static func symbol(_ name: String) -> NSImage {
		if let image = symbols[name] { return image }

		let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)!

		symbols[name] = image

		return image
	}
}
