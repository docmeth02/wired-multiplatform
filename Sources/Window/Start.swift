import Foundation
import SwiftUI

#if os(Windows)
import TepWinUI
import WinSDK

extension StartConnection {
	static let given: StartConnection? = {
		let environment = ProcessInfo.processInfo.environment

		return environment["WIRED_ADDRESS"].map { address in
			StartConnection(address: address, login: environment["WIRED_LOGIN"] ?? "", password: environment["WIRED_PASSWORD"] ?? "",
				page: environment["WIRED_PAGE"] ?? "")
		}
	}()
}

/// Called by TepWinUI.Launcher.exe, which has the window.
@_cdecl("wired_window_create_session")
public func createWiredWindowSession() -> UInt64 {
	TepUIThread.withUIThread {
		writeErrorsToFile()

		return TepWinUISessionRegistry.shared.createAppSession(WindowApp())
	} ?? 0
}

/// A program with a window has nowhere to write why it ends. The runtime of .NET and that of Swift do so to these.
private func writeErrorsToFile() {
	guard GetFileType(GetStdHandle(STD_ERROR_HANDLE)) == FILE_TYPE_UNKNOWN,
		let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }

	let file = folder.appendingPathComponent("wired-window", isDirectory: true).appendingPathComponent("errors.log")

	try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)

	var stream: UnsafeMutablePointer<FILE>?

	let result = withWidePath(file.path) { path in
		"w".withCString(encodedAs: UTF16.self) { _wfreopen_s(&stream, path, $0, __acrt_iob_func(2)) }
	}

	guard result == 0 else { return }

	setvbuf(__acrt_iob_func(2), nil, _IONBF, 0)
	SetStdHandle(STD_ERROR_HANDLE, HANDLE(bitPattern: _get_osfhandle(_fileno(__acrt_iob_func(2)))))
}
#else
import TepGTK

extension StartConnection {
	static let given: StartConnection? = {
		let arguments = CommandLine.arguments

		return arguments.count > 3 ? StartConnection(address: arguments[1], login: arguments[2], password: arguments[3],
			page: arguments.count > 4 ? arguments[4] : "") : nil
	}()
}

@main @MainActor
struct WiredWindow {
	static func main() {
		let host = GTK4AppHost(applicationID: "com.zanka.WiredClassic", title: "Wired Classic")

		_ = host.run(app: WindowApp())
	}
}
#endif
