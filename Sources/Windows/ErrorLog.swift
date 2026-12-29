import Foundation
import WinSDK

/// A program with a window has nowhere to write why it ends. The runtime of .NET and that of Swift do so to errors.log in this
/// folder of the application data.
func writeErrors(toFileIn folder: String) {
	guard GetFileType(GetStdHandle(STD_ERROR_HANDLE)) == FILE_TYPE_UNKNOWN,
		let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }

	let file = support.appendingPathComponent(folder, isDirectory: true).appendingPathComponent("errors.log")

	try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)

	// The server that this application starts must not keep the file, and another window may have it open.
	let isOpen = file.path.withCString(encodedAs: UTF16.self) { path in
		"wN".withCString(encodedAs: UTF16.self) { _wfreopen(path, $0, __acrt_iob_func(2)) != nil }
	}

	// Without a valid stream, whoever writes to it ends the application.
	if !isOpen {
		let isIgnored = "NUL".withCString(encodedAs: UTF16.self) { path in
			"wN".withCString(encodedAs: UTF16.self) { _wfreopen(path, $0, __acrt_iob_func(2)) != nil }
		}

		guard isIgnored else { return }
	}

	setvbuf(__acrt_iob_func(2), nil, _IONBF, 0)
	SetStdHandle(STD_ERROR_HANDLE, HANDLE(bitPattern: _get_osfhandle(_fileno(__acrt_iob_func(2)))))
}
