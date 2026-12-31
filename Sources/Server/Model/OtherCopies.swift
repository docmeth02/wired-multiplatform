import Foundation

// The Mac app was called Wired Server before, and takes over the server of a copy with that name. Here it never had another name.

struct OtherCopy {}

@MainActor
struct OtherCopies {
	func find(again: Bool) -> [OtherCopy] { [] }
}

/// The job of launchd that runs the server on the Mac. See ServerProcess for these systems.
final class WCLaunchAgent {
	static func shared() -> WCLaunchAgent! { WCLaunchAgent() }

	func oldApplicationName() -> String? { nil }
	func checkLocation(ofApplication path: String) throws {}

	/// Whether a server that is stopped now would start again.
	func canStart() throws {}

	func startsAtLogin() -> Bool { WCServer.shared().startsAtLogin() }

	/// Also ends one that doesn't listen yet, or not any more.
	func remove() throws {
		if ServerProcess.find() != nil { try WCServer.shared().stop() }
	}

	func programError() -> any Error {
		serverError(String(localized: "The server could not be started"), WCServer.shared().executablePath())
	}
}
