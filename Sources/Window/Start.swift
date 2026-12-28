import Foundation
import SwiftUI

#if os(Windows)
import TepWinUI
import WinSDK

/// Called by TepWinUI.Launcher.exe, which has the window. Scripts have the server and the account in the environment.
@_cdecl("wired_window_create_session")
public func createWiredWindowSession() -> UInt64 {
	TepUIThread.withUIThread {
		let environment = ProcessInfo.processInfo.environment
		writeErrorsToFile()

		let model = WindowModel()

		model.page = environment["WIRED_PAGE"].flatMap(WindowPage.init) ?? .chat

		if let address = environment["WIRED_ADDRESS"] {
			Task { await model.connect(to: address, login: environment["WIRED_LOGIN"] ?? "", password: environment["WIRED_PASSWORD"] ?? "") }
		}

		return TepWinUISessionRegistry.shared.createSession { WindowView(model: model) }
	} ?? 0
}

/// A program with a window has nowhere to write why it ends. The runtime of .NET and that of Swift do so to these.
private func writeErrorsToFile() {
	guard GetFileType(GetStdHandle(STD_ERROR_HANDLE)) == FILE_TYPE_UNKNOWN,
		let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }

	let file = folder.appendingPathComponent("wired-window", isDirectory: true).appendingPathComponent("errors.log")

	try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)

	var stream: UnsafeMutablePointer<FILE>?

	guard freopen_s(&stream, file.path, "w", __acrt_iob_func(2)) == 0 else { return }

	setvbuf(__acrt_iob_func(2), nil, _IONBF, 0)
	SetStdHandle(STD_ERROR_HANDLE, HANDLE(bitPattern: _get_osfhandle(_fileno(__acrt_iob_func(2)))))
}
#else
import TepGTK

@main @MainActor
struct WiredWindow {
	static func main() {
		let arguments = CommandLine.arguments
		let model = WindowModel()

		if arguments.count > 4, let page = WindowPage(rawValue: arguments[4]) {
			model.page = page
		}

		if arguments.count > 3 {
			Task { await model.connect(to: arguments[1], login: arguments[2], password: arguments[3]) }
		}

		let host = GTK4AppHost(applicationID: "com.zanka.wired.Window", title: "Wired Classic", defaultWidth: 1000, defaultHeight: 640)

		_ = host.run { WindowView(model: model) }
	}
}
#endif
