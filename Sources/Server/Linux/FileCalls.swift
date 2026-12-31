import CServer
import Foundation
import Glibc

/// What `Files` and `FileCopier` need of the system. Where something fails, the reason is in `errno`.
enum FileCalls {
	struct Status {
		let kind: Files.Information.Kind
		let size: UInt64
		let volume: UInt64
		let number: UInt64
		fileprivate let mode: mode_t
		fileprivate let times: [timespec]

		fileprivate init(_ information: stat) {
			kind = switch information.st_mode & S_IFMT {
			case S_IFREG: .file
			case S_IFDIR: .folder
			default: .other
			}
			size = UInt64(max(information.st_size, 0))
			volume = UInt64(information.st_dev)
			number = UInt64(information.st_ino)
			mode = information.st_mode
			times = [information.st_atim, information.st_mtim]
		}
	}

	static func status(of path: String, followsLinks: Bool) -> Status? {
		var information = Glibc.stat()

		return (followsLinks ? stat(path, &information) : lstat(path, &information)) == 0 ? Status(information) : nil
	}

	static func status(of descriptor: Int32) -> Status? {
		var information = Glibc.stat()

		return fstat(descriptor, &information) == 0 ? Status(information) : nil
	}

	static func realPath(_ path: String) -> String? {
		guard let real = realpath(path, nil) else { return nil }

		defer { free(real) }

		return String(cString: real)
	}

	static func target(ofLink path: String) -> String? {
		try? FileManager.default.destinationOfSymbolicLink(atPath: path)
	}

	static func names(in folder: String) -> [String]? {
		guard let directory = opendir(folder) else { return nil }

		defer { closedir(directory) }

		var names: [String] = []

		errno = 0

		while let entry = readdir(directory) {
			let name = withUnsafeBytes(of: &entry.pointee.d_name) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }

			if name != ".", name != ".." { names.append(name) }

			errno = 0
		}

		return errno == 0 ? names : nil
	}

	static func isReadable(_ path: String) -> Bool { access(path, R_OK) == 0 }
	static func isWritable(_ path: String) -> Bool { access(path, W_OK) == 0 }

	static func freeSpace(at path: String) -> UInt64? {
		var information = statvfs()

		return statvfs(path, &information) == 0 ? UInt64(information.f_bavail) * UInt64(information.f_frsize) : nil
	}

	/// Where drives are mounted. The Flatpak can only reach these as well.
	static let volumesForDocuments = ["/media", "/run/media", "/mnt"]
	/// The shell finds programs in the first one if there is one, and nobody would look for shared files in the other.
	static let foldersOfPrograms: Set<String> = ["bin", "snap"]

	static var bootSession: String {
		((try? String(contentsOfFile: "/proc/sys/kernel/random/boot_id", encoding: .utf8)) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
	}

	// MARK: - Open files

	static func openForReading(_ path: String) -> Int32 {
		open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
	}

	/// Whether no link has led there.
	static func path(of descriptor: Int32, isAt path: String) -> Bool {
		(try? FileManager.default.destinationOfSymbolicLink(atPath: "/proc/self/fd/\(descriptor)")) == Files.standardized(path)
	}

	static func create(_ path: String) -> Int32 {
		open(path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
	}

	/// It gets the permissions of another file later.
	static func createLikeOthers(_ path: String) -> Int32 { create(path) }

	static func read(_ descriptor: Int32, _ buffer: UnsafeMutableRawBufferPointer) -> Int {
		Glibc.read(descriptor, buffer.baseAddress, buffer.count)
	}

	static func write(_ descriptor: Int32, _ bytes: UnsafeRawBufferPointer) -> Int {
		Glibc.write(descriptor, bytes.baseAddress, bytes.count)
	}

	static func synchronize(_ descriptor: Int32) -> Bool { fsync(descriptor) == 0 }
	static func close(_ descriptor: Int32) { Glibc.close(descriptor) }

	static func synchronize(_ path: String) -> Bool {
		let descriptor = open(path, O_RDONLY | O_CLOEXEC)

		guard descriptor >= 0 else { return false }

		defer { close(descriptor) }

		return synchronize(descriptor)
	}

	/// Without those that let a program run as somebody else. This user must be able to delete it again. Not every volume has
	/// permissions, or attributes of the user.
	static func setAttributes(of target: Int32, like source: Int32, _ status: Status) {
		wired_copy_user_attributes(source, target)
		fchmod(target, wired_mode_without_list(source, status.mode) & 0o777 | (status.kind == .folder ? 0o700 : 0o600))
		futimens(target, status.times)
	}

	static func setAttributes(ofFolder path: String, like otherPath: String, _ status: Status) {
		let target = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
		let source = open(otherPath, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)

		if target >= 0 { setAttributes(of: target, like: source, status) }

		for descriptor in [target, source] where descriptor >= 0 { close(descriptor) }
	}

	// MARK: - Names

	static func link(_ path: String, to newPath: String) -> Bool { Glibc.link(path, newPath) == 0 }
	static func rename(_ path: String, to newPath: String) -> Bool { Glibc.rename(path, newPath) == 0 }
	static func renameWithoutReplacing(_ path: String, to newPath: String) -> Bool { wired_rename(path, newPath, false) == 0 }
	static func exchange(_ path: String, with otherPath: String) -> Bool { wired_rename(otherPath, path, true) == 0 }
	static func removeFolder(_ path: String) -> Bool { rmdir(path) == 0 }
	static func removeFile(_ path: String) -> Bool { unlink(path) == 0 }
	static func makeWritable(_ folder: String) { chmod(folder, 0o700) }
}
