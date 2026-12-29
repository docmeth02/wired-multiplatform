import Foundation
import Glibc

/// Reading, locking and replacing the files that the server uses too, in the same way as it does.
enum StoredFile {
	/// Somebody else has the lock for too long.
	struct Locked: Error {}

	static let dataFolder: URL = {
		let environment = ProcessInfo.processInfo.environment
		let folder = environment["XDG_DATA_HOME"].map { URL(filePath: $0) }
			?? FileManager.default.homeDirectoryForCurrentUser.appending(path: ".local/share")

		return folder.appending(path: "wired-classic-server")
	}()

	/// Where the server, its helper and the default files are.
	static let programFolder = URL(filePath: "/proc/self/exe").resolvingSymlinksInPath().deletingLastPathComponent()

	/// The server names them in its log. It is started by the user, so it could not change to another one.
	static var owner: [String: String] {
		let group = getgrgid(getgid()).map { String(cString: $0.pointee.gr_name) }

		return ["user": NSUserName(), "group": group ?? String(getgid())]
	}

	static func isAbsolute(_ path: String) -> Bool { path.hasPrefix("/") }

	/// Only Windows has short names for files.
	static func long(_ path: String) -> String { path }

	static func expanded(_ path: String) -> String { (path as NSString).expandingTildeInPath }

	private static func error() -> NSError {
		NSError(domain: NSPOSIXErrorDomain, code: Int(errno), userInfo: [NSLocalizedDescriptionKey: String(cString: strerror(errno))])
	}

	private static func check(_ result: Int32) throws {
		if result < 0 { throw error() }
	}

	/// A file that may grow, shrink or be replaced meanwhile.
	struct Reader {
		private let file: FileHandle
		let size: UInt64
		/// Tells whether another file has taken the place of one.
		let identity: String

		init?(_ path: String) {
			var information = Glibc.stat()

			guard let file = FileHandle(forReadingAtPath: path), fstat(file.fileDescriptor, &information) == 0 else { return nil }

			self.file = file
			size = UInt64(information.st_size)
			identity = "\(information.st_dev):\(information.st_ino)"
		}

		/// Everything from there on.
		func read(from position: UInt64) -> Data? {
			(try? file.seek(toOffset: position)).flatMap { try? file.readToEnd() }
		}

		func close() {
			try? file.close()
		}
	}

	static func read(_ path: String) throws -> Data {
		try Data(contentsOf: URL(filePath: path))
	}

	static func resolved(_ path: String) -> String {
		(path as NSString).resolvingSymlinksInPath
	}

	/// The same for all paths that lead to it.
	static func folder(of path: String) throws -> String {
		(resolved(path) as NSString).deletingLastPathComponent
	}

	struct Lock {
		private let descriptor: Int32

		init(folder: String, until deadline: Date) throws {
			descriptor = open(folder, O_RDONLY | O_CLOEXEC)

			guard descriptor >= 0 else { throw error() }

			while flock(descriptor, LOCK_EX | LOCK_NB) < 0 {
				let code = errno

				// Some network volumes have no locks.
				if code == ENOTSUP || code == EOPNOTSUPP || code == ENOLCK { break }

				guard code == EWOULDBLOCK || code == EINTR, deadline > Date() else {
					let error: any Error = code == EWOULDBLOCK ? Locked() : error()

					close(descriptor)

					throw error
				}

				usleep(10_000)
			}
		}

		func unlock() {
			close(descriptor)
		}
	}

	/// Returns the path of a complete file beside the one at the path, with its rights.
	static func write(_ data: Data, beside path: String) throws -> String {
		let path = resolved(path)
		var information = Glibc.stat()
		let mode = stat(path, &information) == 0 ? information.st_mode & 0o777 : 0o600
		var template = Array("\(path).XXXXXX".utf8CString)
		let descriptor = mkstemp(&template)

		guard descriptor >= 0 else { throw error() }

		// A server that is started meanwhile must not get it.
		_ = fcntl(descriptor, F_SETFD, FD_CLOEXEC)

		let temporaryPath = String(cString: template)

		do {
			defer { close(descriptor) }

			try data.withUnsafeBytes { bytes in
				var rest = bytes[...]

				while !rest.isEmpty {
					let count = Glibc.write(descriptor, UnsafeRawBufferPointer(rebasing: rest).baseAddress!, rest.count)

					guard count > 0 else { throw error() }

					rest = rest.dropFirst(count)
				}
			}
			try check(fchmod(descriptor, mode))
			try check(fsync(descriptor))
		} catch {
			unlink(temporaryPath)

			throw error
		}

		return temporaryPath
	}

	static func move(_ temporaryPath: String, over path: String) throws {
		try check(rename(temporaryPath, resolved(path)))
	}

	static func remove(_ path: String) {
		unlink(path)
	}

	/// For a file that only this application writes. A new one is only for the user.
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
	static func exists(_ path: String) -> Bool {
		var information = Glibc.stat()

		return lstat(path, &information) == 0
	}

	/// Where a link to a folder leads, or `nil` for everything else.
	static func target(ofLink path: String) -> String? {
		var isFolder: ObjCBool = false

		guard let target = try? FileManager.default.destinationOfSymbolicLink(atPath: path) else { return nil }

		// One whose folder is missing can still be removed.
		return !FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) || isFolder.boolValue ? target : nil
	}

	static func createLink(at path: String, to target: String) throws {
		try check(symlink(target, path))
	}

	static func removeLink(at path: String) throws {
		guard target(ofLink: path) != nil else { throw serverError(String(cString: strerror(ENOENT)), path) }

		try check(unlink(path))
	}

	static func createPrivateFolder(_ path: String) throws {
		try check(mkdir(path, 0o700))
		// Not less than what was asked for either.
		try check(chmod(path, 0o700))
	}

	static func createFolder(_ path: String) throws {
		try check(mkdir(path, 0o755))
	}
}
