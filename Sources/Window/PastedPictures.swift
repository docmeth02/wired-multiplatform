import SwiftUI
import UniformTypeIdentifiers

/// The counterpart of Views/PastedPictures.swift.
extension NSPasteboard {
	/// Puts the first of the pictures there; these systems have room for one.
	func copy(_ pictures: [PictureFile]) {
		clearContents()

		guard let picture = pictures.first else { return }

		// Only these two go as they are, for the sake of other applications and of animations.
		if picture.kind == .gif {
			setData(picture.data, forType: PasteboardType(UTType.gif.identifier))
		} else {
			setData(picture.kind == .png ? picture.data : (try? picture.image(maximumSide: PicturePreparation.usualSide).file(as: .png)) ?? picture.data, forType: .png)
		}
	}

	/// The picture on the pasteboard. Text comes first, as many applications also offer a picture of it.
	var pictures: [PictureDraft.Source] {
		guard string(forType: .string)?.isEmpty != false, let data = data(forType: .png) else { return [] }

		let name = String(localized: "Picture")

		// Browsers only copy one frame of an animation, with the HTML for it.
		return [Picture.Kind(content: data) == .gif ? .data(data, name: name) : PictureDraft.Source(copied: data, name: name, archive: nil, html: string(forType: .html))]
	}

	/// Whether files were copied that can be pictures. File managers of Linux also offer their paths as text, which is pasted if they are others.
	var hasPictureFiles: Bool {
		guard _hasFiles else { return false }

		let paths = (string(forType: .string) ?? "").split(whereSeparator: \.isNewline)

		// Links can be offered in the same way.
		return paths.isEmpty || paths.contains { ($0.hasPrefix("/") || $0.hasPrefix("file:")) && String($0).hasPictureExtension }
	}

	/// They can only be read when they are pasted.
	func pictureFiles() async -> [PictureDraft.Source] {
		await _files().filter { $0.lastPathComponent.hasPictureExtension }.map(PictureDraft.Source.file)
	}
}

private extension String {
	var hasPictureExtension: Bool { UTType(filenameExtension: (self as NSString).pathExtension)?.conforms(to: .image) == true }
}
