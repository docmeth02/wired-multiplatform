import Foundation
import WinSDK
import ucrt

// The functions of POSIX that the shared sources use. Those of the C library here take no names in UTF-8, know no links
// and change the ends of lines.

typealias off_t = Int64

let O_RDONLY = _O_RDONLY, O_WRONLY = _O_WRONLY, O_RDWR = _O_RDWR, O_CREAT = _O_CREAT, O_EXCL = _O_EXCL
let O_CLOEXEC = _O_NOINHERIT, O_NONBLOCK: Int32 = 0
/// Refuses links only at the end of the path.
let O_NOFOLLOW_ANY: Int32 = 1 << 30

let S_IFMT: Int32 = 0o170000, S_IFREG: Int32 = 0o100000, S_IFDIR: Int32 = 0o040000, S_IFLNK: Int32 = 0o120000

/// C has a type and a function with this name. Swift can't declare both, so the call creates a value, which is compared
/// with 0 like the result of the function.
struct stat {
	var st_mode: Int32 = 0
	var st_size: Int64 = 0
	private var result: Int32 = 0

	init() {}

	init(_ path: String, _ status: inout stat) {
		var information = _stat64()

		result = path.withCString(encodedAs: UTF16.self) { _wstat64($0, &information) }

		if result == 0 {
			status = stat(information)
		}
	}

	fileprivate init(_ information: _stat64) {
		st_mode = Int32(information.st_mode) & S_IFMT
		st_size = information.st_size
	}

	fileprivate static let link: stat = {
		var status = stat()

		status.st_mode = S_IFLNK

		return status
	}()

	static func == (status: stat, result: Int32) -> Bool { status.result == result }
}

func lstat(_ path: String, _ status: inout stat) -> Int32 {
	if isLink(path) {
		status = .link

		return 0
	}

	return stat(path, &status) == 0 ? 0 : -1
}

func fstat(_ descriptor: Int32, _ status: inout stat) -> Int32 {
	var information = _stat64()

	guard _fstat64(descriptor, &information) == 0 else { return -1 }

	status = stat(information)

	return 0
}

/// Files that are only in the cloud are reparse points as well, but no links.
private func isLink(_ path: String) -> Bool {
	var data = WIN32_FIND_DATAW()

	// These would be a pattern, and can't be part of a name.
	guard !path.contains(where: { $0 == "*" || $0 == "?" }) else { return false }

	let handle = path.withCString(encodedAs: UTF16.self) { FindFirstFileW($0, &data) }

	guard let handle, handle != INVALID_HANDLE_VALUE else { return false }

	FindClose(handle)

	return data.dwFileAttributes & DWORD(FILE_ATTRIBUTE_REPARSE_POINT) != 0
		&& [0xA000_000C, 0xA000_0003].contains(data.dwReserved0)
}

func open(_ path: String, _ flags: Int32, _ mode: Int32) -> Int32 { openFile(path, flags) }

private func openFile(_ path: String, _ flags: Int32) -> Int32 {
	if flags & O_NOFOLLOW_ANY != 0, isLink(path) {
		_set_errno(ELOOP)

		return -1
	}

	var descriptor: Int32 = -1
	let error = path.withCString(encodedAs: UTF16.self) {
		_wsopen_s(&descriptor, $0, flags & ~O_NOFOLLOW_ANY | _O_BINARY, _SH_DENYNO, _S_IREAD | _S_IWRITE)
	}

	return error == 0 ? descriptor : -1
}

@discardableResult
func close(_ descriptor: Int32) -> Int32 { _close(descriptor) }

func lseek(_ descriptor: Int32, _ offset: off_t, _ origin: Int32) -> off_t { _lseeki64(descriptor, offset, origin) }

func ftruncate(_ descriptor: Int32, _ size: off_t) -> Int32 { _chsize_s(descriptor, size) == 0 ? 0 : -1 }

func mkdir(_ path: String, _ mode: Int32) -> Int32 { path.withCString(encodedAs: UTF16.self) { _wmkdir($0) } }

@discardableResult
func unlink(_ path: String) -> Int32 { path.withCString(encodedAs: UTF16.self) { _wunlink($0) } }

let RENAME_EXCL = 1

/// Fails if there is something with the new name.
func renamex_np(_ from: String, _ to: String, _ flags: UInt32) -> Int32 { move(from, to, 0) }

func rename(_ from: String, _ to: String) -> Int32 { move(from, to, DWORD(MOVEFILE_REPLACE_EXISTING)) }

private func move(_ from: String, _ to: String, _ flags: DWORD) -> Int32 {
	let isMoved = from.withCString(encodedAs: UTF16.self) { from in
		to.withCString(encodedAs: UTF16.self) { MoveFileExW(from, $0, flags) }
	}

	guard !isMoved else { return 0 }

	let error = switch Int32(GetLastError()) {
	case ERROR_ALREADY_EXISTS, ERROR_FILE_EXISTS: EEXIST
	case ERROR_FILE_NOT_FOUND, ERROR_PATH_NOT_FOUND: ENOENT
	case ERROR_INVALID_NAME: EINVAL
	case ERROR_DISK_FULL: ENOSPC
	default: EACCES
	}

	_set_errno(error)

	return -1
}

/// The result has to be freed.
func realpath(_ path: String, _ buffer: UnsafeMutablePointer<CChar>?) -> UnsafeMutablePointer<CChar>? {
	guard FileManager.default.fileExists(atPath: path) else {
		_set_errno(ENOENT)

		return nil
	}

	return _strdup(URL(filePath: path).resolvingSymlinksInPath().path)
}

/// The names that the shared sources use for functions of the C library.
enum Darwin {
	static func open(_ path: String, _ flags: Int32, _ mode: Int32) -> Int32 { openFile(path, flags) }
	static func read(_ descriptor: Int32, _ buffer: UnsafeMutableRawPointer?, _ count: Int) -> Int {
		Int(_read(descriptor, buffer, UInt32(min(count, Int(Int32.max)))))
	}
	static func write(_ descriptor: Int32, _ buffer: UnsafeRawPointer?, _ count: Int) -> Int {
		Int(_write(descriptor, buffer, UInt32(min(count, Int(Int32.max)))))
	}
	@discardableResult
	static func close(_ descriptor: Int32) -> Int32 { _close(descriptor) }
}

/// See Model/ShellCommand.swift. A port would run what the user types with cmd.exe.
enum ShellCommand {
	static func output(of command: String) async throws -> String { throw CocoaError(.featureUnsupported) }
}

extension URL {
	static var settingsFolder: URL {
		FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
	}
	static var cachesDirectory: URL { FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0] }
	static var downloadsDirectory: URL { FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0] }
}
