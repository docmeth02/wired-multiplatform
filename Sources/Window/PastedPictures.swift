import SwiftUI

/// The counterpart of Views/PastedPictures.swift.
extension NSPasteboard {
	/// Puts the first of the pictures there; these systems have room for one.
	func copy(_ pictures: [PictureFile]) {
		clearContents()

		if let picture = pictures.first {
			setData(picture.kind == .png ? picture.data : (try? picture.image(maximumSide: PicturePreparation.usualSide).file(as: .png)) ?? picture.data, forType: .png)
		}
	}

	/// The picture on the pasteboard. Text comes first, as many applications also offer a picture of it.
	var pictures: [PictureDraft.Source] {
		guard string(forType: .string)?.isEmpty != false, let data = data(forType: .png) else { return [] }

		return [.data(data, name: String(localized: "Picture"))]
	}
}
