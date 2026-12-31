import CServer
import Foundation
import ucrt

/// What `Files` and `FileCopier` need of the system, with the functions of libwired, so that names of files are the same as for the
/// server. Where something fails, the reason is in `errno`.
enum FileCalls {
	struct Status {
		let kind: Files.Information.Kind
		let size: UInt64
		let volume: UInt64
		let number: UInt64

		fileprivate init(_ information: wi_windows_stat) {
			// S_IFMT, S_IFREG and S_IFDIR, which two modules have
			kind = switch information.st_mode & 0o170000 {
			case 0o100000: .file
			case 0o040000: .folder
			default: .other
			}
			size = UInt64(max(information.st_size, 0))
			volume = UInt64(information.st_dev)
			number = information.st_ino
		}
	}

	static func status(of path: String, followsLinks: Bool) -> Status? {
		var information = wi_windows_stat()

		return wired_status("/" + path, followsLinks, &information) == 0 ? Status(information) : nil
	}

	static func status(of descriptor: Int32) -> Status? {
		var information = wi_windows_stat()

		return wi_windows_fstat(descriptor, &information) == 0 ? Status(information) : nil
	}

	static func realPath(_ path: String) -> String? {
		var buffer = [CChar](repeating: 0, count: Int(WIRED_PATH_SIZE))

		guard wi_windows_realpath("/" + path, &buffer) != nil else { return nil }

		let path = String(String(cString: buffer).dropFirst())

		// Without the slash, a drive would be the folder where the program is on it.
		return path.hasSuffix(":") ? path + "/" : path
	}

	static func target(ofLink path: String) -> String? {
		var buffer = [CChar](repeating: 0, count: Int(WIRED_PATH_SIZE))

		guard wi_windows_readlink("/" + path, &buffer, buffer.count - 1) > 0 else { return nil }

		let target = String(cString: buffer)

		return target.hasPrefix("/") ? String(target.dropFirst()) : target
	}

	static func names(in folder: String) -> [String]? {
		guard let directory = wi_windows_opendir("/" + folder) else { return nil }

		defer { wi_windows_closedir(directory) }

		var names: [String] = []

		errno = 0

		while let name = wired_next_name(directory) {
			let name = String(cString: name)

			if name != ".", name != ".." { names.append(name) }

			errno = 0
		}

		return errno == 0 ? names : nil
	}

	/// Windows has rights of many kinds, so this tries it.
	static func isReadable(_ path: String) -> Bool {
		let descriptor = wired_open_for_reading("/" + path)

		if descriptor >= 0 { _close(descriptor) }

		return descriptor >= 0
	}

	static func isWritable(_ path: String) -> Bool { wi_windows_access("/" + path, 2) == 0 }

	static func freeSpace(at path: String) -> UInt64? {
		var size: UInt64 = 0

		return wired_free_space(path, &size) ? size : nil
	}

	/// The folder that all users share, and all drives but the one with the system.
	static var volumesForDocuments: [String] {
		let environment = ProcessInfo.processInfo.environment
		let system = (environment["SystemDrive"] ?? "C:").uppercased(), drives = wired_drives()
		let others = (0..<26).filter { drives & (1 << $0) != 0 }.map { String(UnicodeScalar(UInt8(65 + $0))) + ":" }.filter { $0 != system }

		return [environment["PUBLIC"].map { Files.resolved($0.replacing("\\", with: "/")) }].compactMap { $0 } + others
	}

	/// PowerShell runs a file in its folder among the documents each time it starts.
	static let foldersOfPrograms: Set<String> = ["appdata", "powershell", "windowspowershell"]

	static var bootSession: String {
		let session = wired_login_session()

		defer { free(session) }

		return session.map { String(cString: $0) } ?? ""
	}

	// MARK: - Open files

	static func openForReading(_ path: String) -> Int32 { wired_open_without_links("/" + path) }

	/// Whether no link has led there.
	static func path(of descriptor: Int32, isAt path: String) -> Bool {
		guard let status = status(of: descriptor), let real = realPath(path), real.lowercased() == Files.standardized(path).lowercased(),
			let other = Self.status(of: path, followsLinks: false) else { return false }

		return status.volume == other.volume && status.number == other.number
	}

	static func create(_ path: String) -> Int32 { wired_create("/" + path, 0o600) }
	/// It gets the rights that files in this folder have.
	static func createLikeOthers(_ path: String) -> Int32 { wired_create("/" + path, 0o644) }

	static func read(_ descriptor: Int32, _ buffer: UnsafeMutableRawBufferPointer) -> Int {
		Int(_read(descriptor, buffer.baseAddress, UInt32(buffer.count)))
	}

	static func write(_ descriptor: Int32, _ bytes: UnsafeRawBufferPointer) -> Int {
		Int(_write(descriptor, bytes.baseAddress, UInt32(min(bytes.count, 1 << 20))))
	}

	static func synchronize(_ descriptor: Int32) -> Bool { _commit(descriptor) == 0 }
	static func close(_ descriptor: Int32) { _close(descriptor) }

	/// Windows only writes the names in a folder by itself, in the order in which they were changed.
	static func synchronize(_ path: String) -> Bool {
		guard let status = status(of: path, followsLinks: true) else { return false }

		return status.kind == .folder || wired_flush(path)
	}

	static func setAttributes(of target: Int32, like source: Int32, _ status: Status) { wired_copy_times(source, target) }

	static func setAttributes(ofFolder path: String, like otherPath: String, _ status: Status) {
		wired_copy_folder_times("/" + otherPath, "/" + path)
	}

	// MARK: - Names

	static func link(_ path: String, to newPath: String) -> Bool { wi_windows_link("/" + path, "/" + newPath) == 0 }
	static func rename(_ path: String, to newPath: String) -> Bool { wi_windows_rename("/" + path, "/" + newPath) == 0 }

	/// A folder can't be moved while a file in it is open, and programs that look for viruses or copy files to other computers open
	/// each new one for a moment.
	static func renameWithoutReplacing(_ path: String, to newPath: String) -> Bool {
		for _ in 0..<30 {
			if wi_windows_rename_exclusive("/" + path, "/" + newPath) == 0 { return true }

			guard errno == EACCES, status(of: path, followsLinks: false)?.kind == .folder else { break }

			Thread.sleep(forTimeInterval: 0.1)
		}

		return wi_windows_rename_exclusive("/" + path, "/" + newPath) == 0
	}

	static func exchange(_ path: String, with otherPath: String) -> Bool { false }
	static func removeFolder(_ path: String) -> Bool { wi_windows_rmdir("/" + path) == 0 }
	static func removeFile(_ path: String) -> Bool { wi_windows_unlink("/" + path) == 0 }
	static func makeWritable(_ folder: String) {}
}
