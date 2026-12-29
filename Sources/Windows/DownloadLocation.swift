import Foundation
import WinSDK

/// The counterpart of Files/DownloadLocation.swift, for a system where many names of other systems mean something else:
/// a backslash leads to another folder, a colon to a hidden part of a file, and NUL is a device.
struct DownloadLocation: Hashable, Sendable {
	static let partialExtension = ".WiredTransfer"

	let url: URL

	/// The name comes from the server, and must not lead out of the folder. The folder itself must not be a link.
	init(_ name: String, in folder: URL) throws {
		url = folder.appending(path: try Self.finalName(for: name), directoryHint: .notDirectory)
	}

	private init(url: URL) {
		self.url = url
	}

	/// The name of a complete file, without invisible characters. It never looks like that of a partial file, which
	/// could be the one of another download.
	static func finalName(for name: String) throws -> String {
		guard RemotePath.isValidName(name) else { throw TransferError.unusableName(name.printableLine) }

		var finalName = usableName(for: name)

		while let range = partialExtension(of: finalName) {
			finalName = usableName(for: String(finalName[..<range.lowerBound]))
		}

		guard RemotePath.isValidName(finalName) else { throw TransferError.unusableName(name.printableLine) }

		return finalName
	}

	/// The name of a folder, which must not take the place of a partial file.
	static func folderName(for name: String) throws -> String {
		guard RemotePath.isValidName(name) else { throw TransferError.unusableName(name.printableLine) }

		let folderName = usableName(for: name)

		guard !isPartialName(folderName) else { throw TransferError.unusableName(name.printableLine) }

		return folderName
	}

	static func isPartialName(_ name: String) -> Bool {
		partialExtension(of: name) != nil
	}

	private static func partialExtension(of name: String) -> Range<String.Index>? {
		name.range(of: partialExtension, options: [.caseInsensitive, .anchored, .backwards])
	}

	/// The name with an underscore for what Windows doesn't allow, as browsers do it.
	static func usableName(for name: String) -> String {
		let characters = name.printableLine.unicodeScalars.map { "<>:\"/\\|?*".unicodeScalars.contains($0) || $0.value < 32 ? "_" : $0 }
		var usableName = String(String.UnicodeScalarView(characters))
		// Windows leaves these out at the end, which would make it another name.
		let end = usableName.reversed().prefix { $0 == "." || $0 == " " }.count

		usableName = usableName.dropLast(end) + String(repeating: "_", count: end)

		// Also with an extension, these are devices.
		let base = usableName.prefix { $0 != "." }

		if isDevice(base.trimmingCharacters(in: .whitespaces).uppercased()) {
			usableName.insert("_", at: base.endIndex)
		}

		return usableName
	}

	private static func isDevice(_ name: String) -> Bool {
		["CON", "PRN", "AUX", "NUL", "CONIN$", "CONOUT$", "CLOCK$"].contains(name)
			|| name.count == 4 && ["COM", "LPT"].contains(name.prefix(3)) && "0123456789¹²³".contains(name.last!)
	}

	var partialURL: URL {
		URL(filePath: url.path + Self.partialExtension, directoryHint: .notDirectory)
	}

	/// Whether there is something with the final name, which may be a link that leads nowhere.
	var exists: Bool {
		url.kind != nil
	}

	/// Whether the volume can have a file with this name, which is longer while it is loaded.
	var hasUsableName: Bool {
		var status = stat()

		return lstat(partialURL.path, &status) == 0 || !TransferError.isAboutName(errno)
	}

	/// This name, or "name 2", "name 3" and so on.
	func alternative(_ number: Int) -> DownloadLocation {
		guard number > 1 else { return self }

		let name = url.deletingPathExtension().lastPathComponent
		let numberedName = url.pathExtension.isEmpty ? "\(name) \(number)" : "\(name) \(number).\(url.pathExtension)"

		return DownloadLocation(url: url.deletingLastPathComponent().appending(path: numberedName, directoryHint: .notDirectory))
	}

	/// Where a download can continue, or `nil` if the partial file is another one than that on the server. A short file
	/// can't be compared, so it starts again.
	func offset(size remoteSize: UInt64, checksum: String) throws -> UInt64? {
		guard partialURL.kind != nil else { return 0 }

		let file = try LocalFile(reading: partialURL)
		let size = try file.size

		guard size >= LocalFile.checksumLength else { return 0 }

		return try size <= remoteSize && file.checksum() == checksum ? size : nil
	}

	func open(at offset: UInt64) throws -> LocalFile {
		try LocalFile(writing: partialURL, from: offset)
	}

	/// Gives the complete file its name, or the next one that is free. Nothing is replaced.
	func complete() throws -> URL {
		partialURL.quarantine()

		for number in 1... {
			let target = alternative(number).url

			if renamex_np(partialURL.path, target.path, UInt32(RENAME_EXCL)) == 0 {
				return target
			}

			// Looking what is there changes the last error.
			let error = TransferError.system(target)

			guard errno == EEXIST || target.kind != nil else { throw error }
		}

		preconditionFailure("There is always another number")
	}
}

extension URL {
	enum Kind {
		case folder, link, other
	}

	/// What is at this path, without following a link.
	var kind: Kind? {
		var status = stat()

		guard lstat(path, &status) == 0 else { return nil }

		return switch status.st_mode & S_IFMT {
		case S_IFDIR: .folder
		case S_IFLNK: .link
		default: .other
		}
	}

	/// The path without links, so that the same folder never has two names.
	func resolvingLinks() throws -> URL {
		guard let path = realpath(path, nil) else { throw TransferError.system(self) }

		defer { free(path) }

		return URL(filePath: String(cString: path), directoryHint: .isDirectory)
	}

	/// Makes Windows ask before it opens a program from a server, as for downloads of a browser. The mark is a hidden part
	/// of the file, which other volumes than those of Windows can't keep.
	func quarantine() {
		// The mark alone would create an empty file.
		guard kind != nil else { return }

		let mark = Array("[ZoneTransfer]\r\nZoneId=3\r\n".utf8)
		let file = withWidePath(path + ":Zone.Identifier") {
			CreateFileW($0, DWORD(GENERIC_WRITE), DWORD(FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE), nil, DWORD(CREATE_ALWAYS), DWORD(FILE_ATTRIBUTE_NORMAL), nil)
		}

		guard let file, file != INVALID_HANDLE_VALUE else { return }

		var count: DWORD = 0

		WriteFile(file, mark, DWORD(mark.count), &count, nil)
		CloseHandle(file)
	}
}
