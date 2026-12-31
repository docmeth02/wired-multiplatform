import CServer
import Foundation
import ucrt

/// Reading, locking and replacing the files that the server uses too, with the same functions as it. See the one for Linux.
///
/// Paths have the form "C:/Folder/file" here, and a slash in front of that for libwired.
enum StoredFile {
	/// Somebody else has the lock for too long.
	struct Locked: Error {}

	static let dataFolder: URL = {
		let folder = ProcessInfo.processInfo.environment["LOCALAPPDATA"].map { URL(filePath: $0) }
			?? FileManager.default.homeDirectoryForCurrentUser.appending(path: "AppData/Local")

		return URL(filePath: long(folder.path)).appending(path: "Wired Classic Server")
	}()

	/// Where the server, its helper and the default files are.
	static let programFolder: URL = {
		let folder = wired_program_folder()

		defer { free(folder) }

		return URL(filePath: folder.map { String(cString: $0) } ?? ".")
	}()

	/// The server doesn't change to another user on Windows.
	static let owner = ["user": "", "group": ""]

	static func isAbsolute(_ path: String) -> Bool {
		path.contains(/^[A-Za-z]:(\/|$)/)
	}

	static func expanded(_ path: String) -> String {
		let path = path.replacing("\\", with: "/")

		return path == "~" || path.hasPrefix("~/") ? FileManager.default.homeDirectoryForCurrentUser.path + path.dropFirst() : path
	}

	/// Windows itself uses short names such as "DOCUME~1" in some places. Of a path that doesn't exist, this changes what there is of it.
	static func long(_ path: String) -> String {
		if let long = wired_long_path(path) {
			defer { free(long) }

			return String(cString: long).replacing("\\", with: "/")
		}

		let folder = (path as NSString).deletingLastPathComponent, name = (path as NSString).lastPathComponent

		guard !folder.isEmpty, folder != path, isAbsolute(folder) else { return path }

		let start = long(folder)

		// Only the root of a drive ends with one.
		return start.hasSuffix("/") ? start + name : start + "/" + name
	}

	private static func error() -> NSError {
		let code = errno

		return NSError(domain: NSPOSIXErrorDomain, code: Int(code), userInfo: [NSLocalizedDescriptionKey: String(cString: strerror(code))])
	}

	private static func check(_ result: Int32) throws {
		if result < 0 { throw error() }
	}

	static func identity(ofFileAt path: String) -> String? {
		var identity = [CChar](repeating: 0, count: Int(WIRED_IDENTITY_SIZE))

		return wired_identity(path, &identity) ? String(cString: identity) : nil
	}

	private static func contents(of descriptor: Int32) throws -> Data {
		var data = Data(), buffer = [UInt8](repeating: 0, count: 65536)

		while true {
			let count = _read(descriptor, &buffer, UInt32(buffer.count))

			try check(count)

			if count == 0 { return data }

			data.append(contentsOf: buffer[..<Int(count)])
		}
	}

	static func read(_ path: String) throws -> Data {
		let descriptor = wired_open_for_reading("/" + path)

		guard descriptor >= 0 else { throw error() }

		defer { _close(descriptor) }

		return try contents(of: descriptor)
	}

	/// A file that may grow, shrink or be replaced meanwhile.
	struct Reader {
		private let descriptor: Int32
		let size: UInt64
		/// Tells whether another file has taken the place of one.
		let identity: String

		init?(_ path: String) {
			var identity = [CChar](repeating: 0, count: Int(WIRED_IDENTITY_SIZE))

			descriptor = wired_open_for_reading("/" + path)

			guard descriptor >= 0 else { return nil }

			guard wired_descriptor_identity(descriptor, &identity) else {
				_close(descriptor)

				return nil
			}

			size = UInt64(max(_filelengthi64(descriptor), 0))
			self.identity = String(cString: identity)
		}

		/// Everything from there on.
		func read(from position: UInt64) -> Data? {
			_lseeki64(descriptor, Int64(position), SEEK_SET) >= 0 ? try? contents(of: descriptor) : nil
		}

		func close() {
			_close(descriptor)
		}
	}

	/// Without links, and with the letters as they are on the disk. Of a path that doesn't exist, that is what there is of it.
	static func resolved(_ path: String) -> String {
		var buffer = [CChar](repeating: 0, count: Int(WIRED_PATH_SIZE))

		if wi_windows_realpath("/" + path, &buffer) != nil {
			return String(String(cString: buffer).dropFirst())
		}

		let folder = (path as NSString).deletingLastPathComponent, name = (path as NSString).lastPathComponent

		return folder.isEmpty || folder == path || !isAbsolute(folder) ? path : resolved(folder) + "/" + name
	}

	/// The same for all paths that lead to it.
	static func folder(of path: String) throws -> String {
		(resolved(path) as NSString).deletingLastPathComponent
	}

	struct Lock {
		private let descriptor: Int32

		init(folder: String, until deadline: Date) throws {
			while true {
				let descriptor = wired_lock_folder("/" + folder)

				if descriptor >= 0 {
					self.descriptor = descriptor

					return
				}

				guard errno == EWOULDBLOCK else { throw error() }

				if deadline <= Date() { throw Locked() }

				Thread.sleep(forTimeInterval: 0.01)
			}
		}

		func unlock() {
			_close(descriptor)
		}
	}

	/// Returns the path of a complete file beside the one at the path. Only the user may read it, as what is written here belongs
	/// to nobody else.
	static func write(_ data: Data, beside path: String) throws -> String {
		var template = Array("/\(resolved(path)).XXXXXX".utf8CString)
		let descriptor = wi_windows_mkstemp(&template)

		guard descriptor >= 0 else { throw error() }

		let temporaryPath = String(String(cString: template).dropFirst())

		do {
			defer { _close(descriptor) }

			try data.withUnsafeBytes { bytes in
				var rest = bytes[...]

				while !rest.isEmpty {
					let count = _write(descriptor, UnsafeRawBufferPointer(rebasing: rest).baseAddress!, UInt32(min(rest.count, 1 << 20)))

					guard count > 0 else { throw error() }

					rest = rest.dropFirst(Int(count))
				}
			}
			try check(_commit(descriptor))
		} catch {
			remove(temporaryPath)

			throw error
		}

		return temporaryPath
	}

	static func move(_ temporaryPath: String, over path: String) throws {
		try check(wi_windows_rename("/" + temporaryPath, "/" + resolved(path)))
	}

	static func remove(_ path: String) {
		wi_windows_unlink("/" + path)
	}

	/// For a file that only this application writes.
	static func replace(_ path: String, with data: Data) throws {
		let temporaryPath = try write(data, beside: path)

		do {
			try move(temporaryPath, over: path)
		} catch {
			remove(temporaryPath)

			throw error
		}
	}

	/// Also true for a link that leads nowhere.
	static func exists(_ path: String) -> Bool { wired_exists(path) }

	/// Where a link to a folder leads, or `nil` for everything else.
	static func target(ofLink path: String) -> String? {
		var buffer = [CChar](repeating: 0, count: Int(WIRED_PATH_SIZE)), isFolder: ObjCBool = false

		guard wi_windows_readlink("/" + path, &buffer, buffer.count - 1) > 0 else { return nil }

		let target = String(cString: buffer)

		// One whose folder is missing can still be removed.
		return !FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) || isFolder.boolValue
			? target.hasPrefix("/") ? String(target.dropFirst()) : target : nil
	}

	/// To a folder on a disk of this computer. That needs no rights of an administrator.
	static func createLink(at path: String, to target: String) throws {
		try check(wi_windows_symlink("/" + target, "/" + path))
	}

	static func removeLink(at path: String) throws {
		guard target(ofLink: path) != nil else { throw serverError(String(cString: strerror(ENOENT)), path) }

		try check(wi_windows_unlink("/" + path))
	}

	static func createPrivateFolder(_ path: String) throws {
		try check(wi_windows_mkdir("/" + path, 0o700))
	}

	static func createFolder(_ path: String) throws {
		try check(wi_windows_mkdir("/" + path, 0o755))
	}
}
