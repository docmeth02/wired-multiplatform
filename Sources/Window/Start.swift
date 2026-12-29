import Foundation
import SwiftUI

#if os(Windows)
import TepWinUI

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
		writeErrors(toFileIn: "wired-window")

		return TepWinUISessionRegistry.shared.createAppSession(WindowApp())
	} ?? 0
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
