import Foundation
import SwiftUI

#if os(Windows)
import TepWinUI

/// Called by TepWinUI.Launcher.exe, which has the window. The server and the account are in the environment.
@_cdecl("wired_window_create_session")
public func createWiredWindowSession() -> UInt64 {
	TepUIThread.withUIThread {
		let environment = ProcessInfo.processInfo.environment
		let model = WindowModel()

		model.page = environment["WIRED_PAGE"].flatMap(WindowPage.init) ?? .chat
		Task {
			await model.connect(to: environment["WIRED_ADDRESS"] ?? "", login: environment["WIRED_LOGIN"] ?? "guest",
				password: environment["WIRED_PASSWORD"] ?? "")
		}

		return TepWinUISessionRegistry.shared.createSession { WindowView(model: model) }
	} ?? 0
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

		Task { await model.connect(to: arguments[1], login: arguments[2], password: arguments[3]) }

		let host = GTK4AppHost(applicationID: "com.zanka.wired.Window", title: "Wired Classic", defaultWidth: 1000, defaultHeight: 640)

		_ = host.run { WindowView(model: model) }
	}
}
#endif
