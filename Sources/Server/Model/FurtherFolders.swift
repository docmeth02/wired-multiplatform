import Foundation
import Observation

/// Folders elsewhere that clients see beside the shared files, through a link in the folder of those.
@MainActor @Observable
final class FurtherFolders {
	struct Link: Identifiable, Equatable {
		let name: String
		let target: String

		var id: String { name }
	}

	private(set) var links: [Link] = []
	/// Where they are.
	private var folder: String?

	func read(in folder: String?) {
		self.folder = folder

		guard let folder else { return links = [] }

		let names = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []

		links = names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.compactMap { name in
			StoredFile.target(ofLink: folder + "/" + name).map { Link(name: name, target: $0) }
		}
	}

	/// A link to a folder around the shared one, or to one in it, would show the same files again and again.
	func add(_ target: String, in folder: String) throws {
		let folder = StoredFile.resolved(folder), target = StoredFile.resolved(target)
		var isFolder: ObjCBool = false

		guard FileManager.default.fileExists(atPath: target, isDirectory: &isFolder), isFolder.boolValue else {
			throw serverError(String(localized: "“\(target)” cannot be added"), String(localized: "There is no such folder."))
		}

		func isInside(_ path: String, _ other: String) -> Bool { other == "/" || (path + "/").hasPrefix(other + "/") }

		guard !isInside(target, folder), !isInside(folder, target) else {
			throw serverError(String(localized: "“\(target)” cannot be added"), String(localized: "It is in the files folder already, or the files folder is in it."))
		}

		// A drive of Windows, such as "D:", is called by its letter.
		let name = target.count == 2 && target.hasSuffix(":") ? String(target.prefix(1)) : (target as NSString).lastPathComponent
		var free = name, number = 2

		while StoredFile.exists(folder + "/" + free) {
			free = "\(name) \(number)"
			number += 1
		}

		try StoredFile.createLink(at: folder + "/" + free, to: target)
		read(in: folder)
	}

	/// The folder itself stays as it is.
	func remove(_ link: Link) throws {
		guard let folder else { return }

		try StoredFile.removeLink(at: folder + "/" + link.name)
		read(in: folder)
	}
}

/// The helper of the server keeps the computer awake as long as this file exists, see Sources/ServerAgent.
enum KeepAwake {
	private static var path: String { WCExpandWiredPath("keep-awake") }

	static var isOn: Bool { FileManager.default.fileExists(atPath: path) }

	static func set(_ value: Bool) throws {
		if value {
			try StoredFile.replace(path, with: Data())
		} else if isOn {
			try FileManager.default.removeItem(atPath: path)
		}
	}
}
