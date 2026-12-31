import CFileManager
import CWired
import Foundation
import Glibc

/// The names that the shared sources use for functions of the C library.
enum Darwin {
	static func open(_ path: String, _ flags: Int32, _ mode: mode_t) -> Int32 { Glibc.open(path, flags, mode) }
	static func read(_ descriptor: Int32, _ buffer: UnsafeMutableRawPointer?, _ count: Int) -> Int { Glibc.read(descriptor, buffer!, count) }
	static func write(_ descriptor: Int32, _ buffer: UnsafeRawPointer?, _ count: Int) -> Int { Glibc.write(descriptor, buffer!, count) }
	static func close(_ descriptor: Int32) -> Int32 { Glibc.close(descriptor) }
	static func poll(_ descriptors: UnsafeMutablePointer<pollfd>, _ count: Int, _ timeout: Int32) -> Int32 {
		Glibc.poll(descriptors, nfds_t(count), timeout)
	}
}

let RENAME_EXCL = 1

/// Fails if there is something with the new name.
func renamex_np(_ from: String, _ to: String, _ flags: UInt32) -> Int32 { wired_rename_to_new(from, to) }

/// Not a flag of Linux, see `open`.
let O_NOFOLLOW_ANY: Int32 = 1 << 30

/// Like the function of the C library, but it knows the flag of macOS that allows no links on the way.
func open(_ path: String, _ flags: Int32, _ mode: mode_t) -> Int32 {
	guard flags & O_NOFOLLOW_ANY != 0 else { return Glibc.open(path, flags, mode) }

	let names = path.split(separator: "/").map(String.init)

	guard path.hasPrefix("/"), let last = names.last else {
		errno = EINVAL

		return -1
	}

	var folder = Glibc.open("/", O_DIRECTORY | O_CLOEXEC)

	for name in names.dropLast() where folder >= 0 {
		let next = openat(folder, name, O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC | pathOnly)
		let error = errno

		Glibc.close(folder)
		// This is also the error for a link, because that is no folder.
		errno = error
		folder = next
	}

	guard folder >= 0 else { return -1 }

	let descriptor = openat(folder, last, flags & ~O_NOFOLLOW_ANY | O_NOFOLLOW, mode)
	let error = errno

	Glibc.close(folder)
	errno = error

	return descriptor
}

/// O_PATH, which the module for Swift doesn't show. It also opens folders that nobody may list.
private let pathOnly: Int32 = 0o10000000

extension stat {
	/// Its name on the Mac.
	var st_mtimespec: timespec { st_mtim }
}

extension URL {
	static var settingsFolder: URL {
		ProcessInfo.processInfo.environment["XDG_CONFIG_HOME"].map { URL(filePath: $0) }
			?? FileManager.default.homeDirectoryForCurrentUser.appending(path: ".config")
	}

	/// It has another name in other languages.
	static var downloadsDirectory: URL {
		wired_downloads_folder().map { URL(filePath: String(cString: $0), directoryHint: .isDirectory) }
			?? FileManager.default.homeDirectoryForCurrentUser.appending(path: "Downloads", directoryHint: .isDirectory)
	}
}
