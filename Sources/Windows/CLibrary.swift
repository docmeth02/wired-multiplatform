import Foundation
import WinSDK
import ucrt

// The functions of POSIX that the shared sources use. Those of the C library here take no names in UTF-8, know no links
// and change the ends of lines.

typealias off_t = Int64

let O_RDONLY = _O_RDONLY, O_WRONLY = _O_WRONLY, O_RDWR = _O_RDWR, O_CREAT = _O_CREAT, O_EXCL = _O_EXCL
let O_CLOEXEC = _O_NOINHERIT, O_NONBLOCK: Int32 = 0
let O_NOFOLLOW_ANY: Int32 = 1 << 30

let S_IFMT: Int32 = 0o170000, S_IFREG: Int32 = 0o100000, S_IFDIR: Int32 = 0o040000, S_IFLNK: Int32 = 0o120000

/// C has a type and a function with this name. Swift can't declare both, so the call creates a value, which is compared
/// with 0 like the result of the function.
struct stat {
	var st_mode: Int32 = 0
	var st_size: Int64 = 0
	/// Only of an open file.
	var st_mtimespec = timespec()
	private var result: Int32 = 0

	init() {}

	init(_ path: String, _ status: inout stat) {
		let handle = openedForInformation(path)
		var information = BY_HANDLE_FILE_INFORMATION()

		guard let handle else {
			result = -1

			return
		}

		defer { CloseHandle(handle) }

		guard GetFileInformationByHandle(handle, &information) else {
			setError()
			result = -1

			return
		}

		status.st_mode = information.dwFileAttributes & DWORD(FILE_ATTRIBUTE_DIRECTORY) != 0 ? S_IFDIR : S_IFREG
		status.st_size = Int64(information.nFileSizeHigh) << 32 | Int64(information.nFileSizeLow)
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

	// The C library only knows whole seconds.
	var written = FILETIME()

	if let handle = HANDLE(bitPattern: _get_osfhandle(descriptor)), GetFileTime(handle, nil, nil, &written) {
		let time = Int64(written.dwHighDateTime) << 32 | Int64(written.dwLowDateTime)

		status.st_mtimespec = timespec(tv_sec: time / 10_000_000 - 11_644_473_600, tv_nsec: Int32(time % 10_000_000) * 100)
	}

	return 0
}

/// Calls a function of Windows with a path that it takes as it is: it may be long, and no name in it is that of a device or
/// gets another end.
func withWidePath<Result>(_ path: String, _ body: (UnsafePointer<WCHAR>) throws -> Result) rethrows -> Result {
	let path = path.replacing("/", with: "\\")
	let start = path.prefix(3).utf8.map { $0 }
	let widePath = path.hasPrefix("\\\\?\\") ? path : path.hasPrefix("\\\\") ? "\\\\?\\UNC\\" + path.dropFirst(2)
		: start.count == 3 && start[1] == UInt8(ascii: ":") && start[2] == UInt8(ascii: "\\") ? "\\\\?\\" + path : path

	return try widePath.withCString(encodedAs: UTF16.self, body)
}

/// Sets the error of the C library to the last one of Windows.
private func setError() {
	let error = switch Int32(GetLastError()) {
	case ERROR_ALREADY_EXISTS, ERROR_FILE_EXISTS: EEXIST
	case ERROR_FILE_NOT_FOUND, ERROR_PATH_NOT_FOUND: ENOENT
	case ERROR_INVALID_NAME: EINVAL
	case ERROR_FILENAME_EXCED_RANGE: ENAMETOOLONG
	case ERROR_DISK_FULL, ERROR_HANDLE_DISK_FULL: ENOSPC
	case ERROR_DIRECTORY: ENOTDIR
	case ERROR_NOT_SAME_DEVICE: EXDEV
	case ERROR_TOO_MANY_OPEN_FILES: EMFILE
	default: EACCES
	}

	_set_errno(error)
}

/// A handle that can only tell what is at a path, after following links.
private func openedForInformation(_ path: String) -> HANDLE? {
	let handle = withWidePath(path) {
		CreateFileW($0, 0, DWORD(FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE), nil, DWORD(OPEN_EXISTING),
			DWORD(FILE_FLAG_BACKUP_SEMANTICS), nil)
	}

	guard let handle, handle != INVALID_HANDLE_VALUE else {
		setError()

		return nil
	}

	return handle
}

/// Whether something that is open is a link. Files that are only in the cloud are reparse points as well, but no links.
private func isLink(_ handle: HANDLE) -> Bool {
	var information = FILE_ATTRIBUTE_TAG_INFO()

	return GetFileInformationByHandleEx(handle, FileAttributeTagInfo, &information, DWORD(MemoryLayout<FILE_ATTRIBUTE_TAG_INFO>.size))
		&& information.FileAttributes & DWORD(FILE_ATTRIBUTE_REPARSE_POINT) != 0 && [0xA000_000C, 0xA000_0003].contains(information.ReparseTag)
}

/// Opens a folder so that nobody can rename or remove it, or put a link in its place.
private func hold(_ folder: String) -> HANDLE? {
	func open(_ access: Int32) -> HANDLE? {
		let handle = withWidePath(folder) {
			CreateFileW($0, DWORD(access), DWORD(FILE_SHARE_READ | FILE_SHARE_WRITE), nil, DWORD(OPEN_EXISTING),
				DWORD(FILE_FLAG_BACKUP_SEMANTICS | FILE_FLAG_OPEN_REPARSE_POINT), nil)
		}

		return handle == INVALID_HANDLE_VALUE ? nil : handle
	}

	for _ in 0..<20 {
		if let handle = open(FILE_LIST_DIRECTORY) { return handle }

		switch Int32(GetLastError()) {
		// Somebody is renaming or removing it.
		case ERROR_SHARING_VIOLATION: Sleep(5)
		// A folder that the user may not list can only be looked at. It belongs to somebody with more rights.
		case ERROR_ACCESS_DENIED: return open(FILE_READ_ATTRIBUTES)
		default: return nil
		}
	}

	return nil
}

/// Holds all folders on the way to a path, from the first to the last. Returns `nil` and sets the error if one is a link or missing.
private func holdFolders(of path: String) -> [HANDLE]? {
	let path = path.replacing("\\", with: "/")
	var handles: [HANDLE] = []

	// The drive or the server comes first, which is no folder.
	for end in path.indices where path[end] == "/" && path[..<end].drop(while: { $0 == "/" }).contains("/") {
		if let handle = hold(String(path[..<end])) {
			handles.append(handle)

			if !isLink(handle) { continue }

			_set_errno(ELOOP)
		} else {
			setError()
		}

		handles.forEach { CloseHandle($0) }

		return nil
	}

	return handles
}

/// Files that are only in the cloud are reparse points as well, but no links.
private func isLink(_ path: String) -> Bool {
	var data = WIN32_FIND_DATAW()

	// These would be a pattern, and can't be part of a name.
	guard !path.contains(where: { $0 == "*" || $0 == "?" }) else { return false }

	let handle = withWidePath(path) { FindFirstFileW($0, &data) }

	guard let handle, handle != INVALID_HANDLE_VALUE else { return false }

	FindClose(handle)

	return data.dwFileAttributes & DWORD(FILE_ATTRIBUTE_REPARSE_POINT) != 0
		&& [0xA000_000C, 0xA000_0003].contains(data.dwReserved0)
}

func open(_ path: String, _ flags: Int32, _ mode: Int32) -> Int32 { openFile(path, flags) }

private func openFile(_ path: String, _ flags: Int32) -> Int32 {
	let refusesLinks = flags & O_NOFOLLOW_ANY != 0

	guard let folders = refusesLinks ? holdFolders(of: path) : [] else { return -1 }

	defer { folders.forEach { CloseHandle($0) } }

	let access = flags & O_RDWR != 0 ? GENERIC_READ | DWORD(GENERIC_WRITE) : flags & O_WRONLY != 0 ? DWORD(GENERIC_WRITE) : GENERIC_READ
	let creation = flags & O_CREAT == 0 ? OPEN_EXISTING : flags & O_EXCL != 0 ? CREATE_NEW : OPEN_ALWAYS
	// Unlike those of the C library, these files can get another name while they are open.
	let handle = withWidePath(path) {
		CreateFileW($0, access, DWORD(FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE), nil, DWORD(creation),
			DWORD(FILE_ATTRIBUTE_NORMAL) | (refusesLinks ? DWORD(FILE_FLAG_OPEN_REPARSE_POINT) : 0), nil)
	}

	guard let handle, handle != INVALID_HANDLE_VALUE else {
		setError()

		return -1
	}

	if refusesLinks, isLink(handle) {
		CloseHandle(handle)
		_set_errno(ELOOP)

		return -1
	}

	let descriptor = _open_osfhandle(Int(bitPattern: handle), flags & (_O_RDONLY | _O_WRONLY | _O_RDWR | _O_NOINHERIT) | _O_BINARY)

	if descriptor < 0 {
		CloseHandle(handle)
	}

	return descriptor
}

@discardableResult
func close(_ descriptor: Int32) -> Int32 { _close(descriptor) }

func lseek(_ descriptor: Int32, _ offset: off_t, _ origin: Int32) -> off_t { _lseeki64(descriptor, offset, origin) }

func ftruncate(_ descriptor: Int32, _ size: off_t) -> Int32 {
	let error = _chsize_s(descriptor, size)

	guard error != 0 else { return 0 }

	_set_errno(error)

	return -1
}

func mkdir(_ path: String, _ mode: Int32) -> Int32 { succeeds(withWidePath(path) { CreateDirectoryW($0, nil) }) }

@discardableResult
func unlink(_ path: String) -> Int32 { succeeds(withWidePath(path) { DeleteFileW($0) }) }

private func succeeds(_ hasWorked: Bool) -> Int32 {
	if !hasWorked {
		setError()
	}

	return hasWorked ? 0 : -1
}

let RENAME_EXCL = 1

/// Fails if there is something with the new name.
func renamex_np(_ from: String, _ to: String, _ flags: UInt32) -> Int32 { move(from, to, 0) }

func rename(_ from: String, _ to: String) -> Int32 { move(from, to, DWORD(MOVEFILE_REPLACE_EXISTING)) }

private func move(_ from: String, _ to: String, _ flags: DWORD) -> Int32 {
	succeeds(withWidePath(from) { from in withWidePath(to) { MoveFileExW(from, $0, flags) } })
}

/// The result has to be freed.
func realpath(_ path: String, _ buffer: UnsafeMutablePointer<CChar>?) -> UnsafeMutablePointer<CChar>? {
	guard let handle = openedForInformation(path) else { return nil }

	defer { CloseHandle(handle) }

	var characters = [WCHAR](repeating: 0, count: 32768)
	let count = GetFinalPathNameByHandleW(handle, &characters, DWORD(characters.count), DWORD(FILE_NAME_NORMALIZED))

	guard count > 0, count < characters.count else {
		setError()

		return nil
	}

	let finalPath = String(decoding: characters.prefix(Int(count)), as: UTF16.self)
	let share = "\\\\?\\UNC\\"
	// A volume without a letter has a name that only works with this prefix.
	let volume = "\\\\?\\Volume{"

	return _strdup(finalPath.hasPrefix(share) ? "\\\\" + finalPath.dropFirst(share.count)
		: finalPath.hasPrefix("\\\\?\\") && !finalPath.hasPrefix(volume) ? String(finalPath.dropFirst(4)) : finalPath)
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
	/// Windows doesn't name one that is missing, for example because its drive is.
	static var downloadsDirectory: URL {
		FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
			?? FileManager.default.homeDirectoryForCurrentUser.appending(path: "Downloads", directoryHint: .isDirectory)
	}
}

/// The bytes are in the order of the network.
struct in_addr {
	var s_addr: UInt32 = 0
}

/// Reads up to four numbers, of which the last one stands for all bytes that are left. They can be octal and hexadecimal as well.
func inet_aton(_ text: String, _ address: inout in_addr) -> Int32 {
	let parts = text.split(separator: ".", omittingEmptySubsequences: false)

	guard (1...4).contains(parts.count) else { return 0 }

	var result: UInt32 = 0

	for (index, part) in parts.enumerated() {
		let isHexadecimal = part.lowercased().hasPrefix("0x"), isOctal = !isHexadecimal && part.count > 1 && part.first == "0"
		let digits = isHexadecimal ? part.dropFirst(2) : part
		let limit = index < parts.count - 1 ? 0xFF : UInt32.max >> (8 * UInt32(index))

		// Without a sign, which the initializer would take.
		guard digits.first?.isHexDigit == true, let number = UInt32(digits, radix: isHexadecimal ? 16 : isOctal ? 8 : 10), number <= limit else { return 0 }

		result |= index < parts.count - 1 ? number << (24 - 8 * UInt32(index)) : number
	}

	address.s_addr = result.bigEndian

	return 1
}
