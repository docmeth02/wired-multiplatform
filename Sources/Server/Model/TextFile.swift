import Foundation

let WCErrorDomain = "com.zanka.WiredServer"

func WCErrorWithDescription(_ description: String, _ reason: String) -> NSError { serverError(description, reason) }

func serverError(_ description: String, _ reason: String) -> NSError {
	NSError(domain: WCErrorDomain, code: 0, userInfo: [NSLocalizedDescriptionKey: description, NSLocalizedRecoverySuggestionErrorKey: reason])
}

/// A text file that other programs change as well. The classes with these names are written in Objective-C on the Mac, see
/// WiredServer there; what they do with files is in `StoredFile`, for each system.
class WCTextFile {
	private static let lockTimeout = 5.0

	private let filePath: String
	private var data: Data

	init(contentsOfFile path: String) throws {
		filePath = path
		data = try StoredFile.read(path)
		_ = try Self.lines(of: data, path: path)
	}

	func path() -> String! { filePath }

	func lines() -> [String] { (try? Self.lines(of: data, path: filePath)) ?? [] }

	func isChangedOnDisk() -> Bool { (try? StoredFile.read(filePath)) != data }

	/// Whether the user should know about a change on disk before saving.
	func isChangedByOthers() -> Bool { isChangedOnDisk() }

	func isChanged() -> Bool { false }

	func lines(byApplyingChangesTo lines: [String]) throws -> [String] { lines }

	func didSave() {}

	private static func lines(of data: Data, path: String) throws -> [String] {
		guard let string = String(data: data, encoding: .utf8) else {
			throw serverError(String(localized: "Could not read \"\(path)\""), String(localized: "The file is not UTF-8 text."))
		}

		// Swift takes "\r\n" for one character, which is no newline for the server.
		var lines = string.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

		// The text after the last newline is not a line.
		if lines.last?.isEmpty == true {
			lines.removeLast()
		}

		// Editors there may add these, and the server ignores them in its configuration. The file is saved without them.
		#if os(Windows)
		lines = lines.map { $0.unicodeScalars.last == "\r" ? String($0.unicodeScalars.dropLast()) : $0 }
		#endif

		return lines
	}

	private func saveError(_ error: any Error) -> NSError {
		let reason = error is StoredFile.Locked ? String(localized: "Another program is changing it. Your changes are kept, try again in a moment.")
			: error.localizedDescription

		return serverError(String(localized: "Could not save \"\(filePath)\""), reason)
	}

	/// No file is changed unless all of the new ones are there, for which only the names have to be exchanged then.
	static func saveFiles(_ files: [WCTextFile]) throws {
		var locks: [String: StoredFile.Lock] = [:]
		var contents: [Data] = [], temporaryPaths: [String] = []
		let deadline = Date(timeIntervalSinceNow: lockTimeout)

		defer { locks.values.forEach { $0.unlock() } }

		// The server locks the same folders, so none of its changes gets lost between reading and replacing a file. A second
		// lock on a folder would wait for the first one, so files in the same folder share it.
		for file in files {
			do {
				let folder = try StoredFile.folder(of: file.filePath)

				if locks[folder] == nil {
					locks[folder] = try StoredFile.Lock(folder: folder, until: deadline)
				}
			} catch {
				throw file.saveError(error)
			}
		}

		// Other programs may have changed the files since they were read.
		for file in files {
			let lines = try file.lines(byApplyingChangesTo: Self.lines(of: StoredFile.read(file.filePath), path: file.filePath))

			contents.append(Data(lines.map { $0 + "\n" }.joined().utf8))
		}

		// Those that got their name are no longer there.
		defer { temporaryPaths.forEach { StoredFile.remove($0) } }

		for (file, data) in zip(files, contents) {
			do {
				temporaryPaths.append(try StoredFile.write(data, beside: file.filePath))
			} catch {
				throw file.saveError(error)
			}
		}

		for (index, file) in files.enumerated() {
			do {
				try StoredFile.move(temporaryPaths[index], over: file.filePath)
			} catch {
				throw file.saveError(error)
			}

			file.data = contents[index]
			file.didSave()
		}
	}

	func save() throws {
		try Self.saveFiles([self])
	}
}
