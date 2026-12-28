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
func renamex_np(_ from: String, _ to: String, _ flags: UInt32) -> Int32 {
	// Glibc has renameat2, but its module for Swift doesn't show it. A link fails in the same way if the name is taken.
	guard link(from, to) == 0 else { return -1 }

	return unlink(from)
}

/// Refuses links only at the end of the path.
let O_NOFOLLOW_ANY = O_NOFOLLOW

extension URL {
	static var settingsFolder: URL {
		ProcessInfo.processInfo.environment["XDG_CONFIG_HOME"].map { URL(filePath: $0) }
			?? FileManager.default.homeDirectoryForCurrentUser.appending(path: ".config")
	}

	static var cachesDirectory: URL { FileManager.default.homeDirectoryForCurrentUser.appending(path: ".cache") }
	static var downloadsDirectory: URL { FileManager.default.homeDirectoryForCurrentUser.appending(path: "Downloads") }
}
