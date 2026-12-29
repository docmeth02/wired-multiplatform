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
}
