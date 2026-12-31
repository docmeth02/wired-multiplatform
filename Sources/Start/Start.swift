import SwiftUI
@testable import WiredCore

#if os(Windows)
import TepWinUI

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

@main @MainActor
struct WiredWindow {
	static func main() {
		let host = GTK4AppHost(applicationID: "com.zanka.WiredClassic", title: "Wired Classic")

		_ = host.run(app: WindowApp())
	}
}
#endif
