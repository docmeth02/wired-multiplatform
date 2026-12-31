import Foundation

/// The counterpart of Model/Files.swift of the Mac app: what is needed to move files safely, and to find out where they are. The
/// calls themselves are in `FileCalls`, for each system.
enum Files {
	/// A link stays one: what it leads to is replaced. The end of the path may not exist.
	static func resolved(_ path: String) -> String {
		#if os(Windows)
		var folder = standardized(path)
		#else
		// ".." after a link is the folder around what it leads to.
		var folder = (path.hasPrefix("/") ? "/" : "") + path.split(separator: "/").joined(separator: "/")
		#endif
		var names: [String] = []

		// Otherwise, no link in it would be resolved.
		while !exists(folder), let parent = parent(of: folder) {
			names.insert((folder as NSString).lastPathComponent, at: 0)
			folder = parent
		}

		folder = (try? realPath(folder)) ?? folder

		return standardized(names.reduce(folder) { ($0.hasSuffix("/") ? $0 : $0 + "/") + $1 })
	}

	/// Where a link leads to in the end, also if nothing is there. Everything else is just this path.
	static func resolvedTarget(ofLink path: String) -> String {
		var path = path

		for _ in 0..<32 {
			guard let target = FileCalls.target(ofLink: path) else { break }

			path = isAbsolute(target) ? target : (path as NSString).deletingLastPathComponent + "/" + target
		}

		return path
	}

	/// `nil` for the root, which is a drive on Windows.
	private static func parent(of path: String) -> String? {
		guard let slash = path.lastIndex(of: "/"), path.index(after: slash) != path.endIndex else { return nil }

		let parent = String(path[..<slash])

		// Without the slash, a root is nothing on Linux and a folder that changes on Windows.
		return parent.contains("/") ? parent : isAbsolute(parent + "/") ? parent + "/" : nil
	}

	/// Without any link. There must be something.
	static func realPath(_ path: String) throws -> String {
		guard let real = FileCalls.realPath(path) else { throw FileError.unreadable(path, errno) }

		return real
	}

	static func exists(_ path: String) -> Bool {
		FileCalls.status(of: path, followsLinks: false) != nil
	}

	struct Information {
		enum Kind {
			case file, folder, other
		}

		let kind: Kind
		let size: UInt64
	}

	/// Of a link itself unless it is followed. `nil` if nothing is there, or nobody may know it.
	static func information(at path: String, followsLinks: Bool = false) -> Information? {
		FileCalls.status(of: path, followsLinks: followsLinks).map { Information(kind: $0.kind, size: $0.size) }
	}

	static func isFolder(_ path: String) -> Bool {
		information(at: path, followsLinks: true)?.kind == .folder
	}

	/// Why what is there can't be reached, or `nil`.
	static func error(at path: String) -> Int32? {
		FileCalls.status(of: path, followsLinks: true) == nil ? errno : nil
	}

	static func isReadable(_ path: String) -> Bool { FileCalls.isReadable(path) }
	static func isWritable(_ path: String) -> Bool { FileCalls.isWritable(path) }
	static func isAbsolute(_ path: String) -> Bool { StoredFile.isAbsolute(path) }

	/// Without "." and "..", whatever is there.
	static func standardized(_ path: String) -> String {
		var names = path.split(separator: "/")[...]
		// The drive on Windows, and nothing on Linux.
		let root = path.hasPrefix("/") ? "/" : String(names.popFirst() ?? "") + "/"
		var standardized: [Substring] = []

		for name in names where name != "." {
			if name != ".." { standardized.append(name) } else { _ = standardized.popLast() }
		}

		return root + standardized.joined(separator: "/")
	}

	/// Where something can be put for a moment. Nothing is there yet, and no link is in the path.
	static func temporaryURL() -> URL {
		let folder = StoredFile.long(FileManager.default.temporaryDirectory.path)

		return URL(filePath: (try? realPath(folder)) ?? folder).appending(path: UUID().uuidString)
	}

	/// Only the Finder has files that lead to others without being links. The server never follows a shortcut of Windows.
	static func isAlias(_ path: String) -> Bool { false }

	/// A Mac writes such files on volumes that have no attributes. The format of a backup has no place for them.
	static func isAttributes(_ name: String) -> Bool {
		name.hasPrefix("._")
	}

	/// Such a file is not a part of another one here.
	static func hasAttributes(_ path: String) -> Bool { true }

	/// All names in a folder, as clients see them.
	static func names(in folder: String) throws -> [String] {
		guard let names = FileCalls.names(in: folder) else { throw FileError.unreadable(folder, errno) }

		return names
	}

	/// This path, with a number if there is something already.
	static func freePath(_ path: String) -> String {
		// In the root, there are two slashes.
		let path = path.replacing("//", with: "/")
		var freePath = path
		var number = 2

		while exists(freePath) {
			freePath = "\(path) \(number)"
			number += 1
		}

		return freePath
	}

	/// Files that are moved must be on the disk before, in case that the power fails.
	static func synchronize(_ path: String) throws {
		guard FileCalls.synchronize(path) else {
			let reason = String(cString: strerror(errno))

			throw serverError(String(localized: "Could not create “\(path)”"), reason)
		}
	}

	/// Whether both are names of the same file.
	static func isSame(_ path: String, _ otherPath: String) -> Bool {
		guard let status = FileCalls.status(of: path, followsLinks: false),
			let otherStatus = FileCalls.status(of: otherPath, followsLinks: false) else { return false }

		return status.volume == otherStatus.volume && status.number == otherStatus.number
	}

	static func volume(of path: String) -> UInt64? {
		FileCalls.status(of: path, followsLinks: true)?.volume
	}

	/// Whether it is there, and not on the disk where people have their folders.
	static func isOnOtherVolume(_ path: String) -> Bool {
		volume(of: path).map { $0 != volume(of: FileManager.default.homeDirectoryForCurrentUser.path) } ?? false
	}

	/// Whether it is this folder, or somewhere in it, whatever the name of the folder is. The path itself may not exist.
	static func isInside(_ path: String, _ folder: String) -> Bool {
		var path = resolved(path)

		guard let folderStatus = FileCalls.status(of: folder, followsLinks: true) else { return path == folder || path.hasPrefix(folder + "/") }

		while true {
			if let status = FileCalls.status(of: path, followsLinks: true), status.volume == folderStatus.volume, status.number == folderStatus.number {
				return true
			}

			guard let parent = parent(of: path) else { return false }

			path = parent
		}
	}

	/// The folders in which people keep their files. What is in others belongs to the system.
	static var foldersForDocuments: [String] {
		[resolved(StoredFile.long(FileManager.default.homeDirectoryForCurrentUser.path))] + FileCalls.volumesForDocuments
	}

	/// Whether programs keep their files in a folder with this name, also if it is in one of those. Linux hides most of them.
	static func isForPrograms(_ name: some StringProtocol) -> Bool { FileCalls.foldersOfPrograms.contains(name.lowercased()) }

	// MARK: - Changing

	/// Nobody else can see what is in it. Fails if something is there.
	static func createPrivateFolder(_ path: String, withParents: Bool = false) throws {
		if withParents {
			if isFolder(path) { return }

			if let parent = parent(of: path) { try createPrivateFolder(parent, withParents: true) }
		}

		do {
			try StoredFile.createPrivateFolder(path)
		} catch {
			// Another program may have been quicker.
			if withParents, isFolder(path) { return }

			throw FileError.unwritable(path, Int32((error as NSError).code))
		}
	}

	static func createFolder(_ path: String) throws {
		do {
			try StoredFile.createFolder(path)
		} catch {
			throw FileError.unwritable(path, Int32((error as NSError).code))
		}
	}

	/// Nobody else can read it.
	static func createPrivateFile(_ path: String, _ contents: Data) throws {
		let descriptor = FileCalls.create(path)

		guard descriptor >= 0 else { throw FileError.unwritable(path, errno) }

		defer { FileCalls.close(descriptor) }

		try contents.withUnsafeBytes { try FileCopier.write($0, to: descriptor, at: path) }
	}

	/// An empty one.
	static func removeFolder(_ path: String) -> Bool { FileCalls.removeFolder(path) }

	/// Gives a file a second name. Folders have only one, and so do files on some volumes.
	static func link(_ path: String, to newPath: String) -> Bool {
		// Linux gives a link itself a second name.
		information(at: path)?.kind == .file && FileCalls.link(path, to: newPath)
	}

	/// At once, so that something is there at any moment. What was there is gone.
	static func replace(_ path: String, with otherPath: String) throws {
		guard FileCalls.rename(otherPath, to: path) else { throw moveError(path) }
	}

	/// Each gets the name of the other, at once. Not every volume can do this, and Windows can't at all.
	static func exchange(_ path: String, with otherPath: String) -> Bool { FileCalls.exchange(path, with: otherPath) }

	/// Of a folder, for one program at a time. It ends with the process as well.
	struct Lock {
		private let lock: StoredFile.Lock

		/// `nil` if another program has it, unless this waits.
		init?(_ folder: String, waits: Bool) {
			guard let lock = try? StoredFile.Lock(folder: folder, until: waits ? .distantFuture : .distantPast) else { return nil }

			self.lock = lock
		}

		func unlock() {
			lock.unlock()
		}
	}

	/// Another one after the computer was started again, and on Windows also after each login.
	static var bootSession: String { FileCalls.bootSession }

	/// Never replaces anything.
	static func rename(_ path: String, to newPath: String) throws {
		if FileCalls.renameWithoutReplacing(path, to: newPath) { return }

		// Not every volume knows this.
		if [EINVAL, ENOSYS, ENOTSUP].contains(errno), !exists(newPath), FileCalls.rename(path, to: newPath) { return }

		throw moveError(path)
	}

	static func moveError(_ path: String) -> any Error {
		let reason = String(cString: strerror(errno))

		return serverError(String(localized: "Could not move “\(path)”"), reason)
	}

	/// With everything in it, also if somebody has taken the permission to change it from themselves.
	static func removeTree(_ path: String) throws {
		guard let information = information(at: path) else { return }

		if information.kind == .folder {
			FileCalls.makeWritable(path)

			for name in try names(in: path) {
				try removeTree(path + "/" + name)
			}
		}

		let isRemoved = information.kind == .folder ? FileCalls.removeFolder(path) : FileCalls.removeFile(path)

		let reason = String(cString: strerror(errno))

		guard isRemoved || !exists(path) else {
			throw serverError(String(localized: "Could not delete “\(path)”"), reason)
		}
	}

	/// Before something is written there. A volume that doesn't say how much is free finds out by itself.
	static func checkSpace(for size: UInt64, at path: String) throws {
		guard let available = FileCalls.freeSpace(at: path), size > available else { return }

		throw serverError(String(localized: "There is not enough space in “\(path)”"),
			String(localized: "\(formatted(size)) are needed, and \(formatted(available)) are free."))
	}

	static func formatted(_ size: UInt64) -> String {
		Int64(clamping: size).formatted(.byteCount(style: .file))
	}

	/// Whether a copy from one folder to the other takes no space. The copies here are always whole ones.
	static func canClone(from path: String, to otherPath: String) -> Bool { false }
}
