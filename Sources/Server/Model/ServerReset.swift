import Foundation

/// The counterpart of Model/ServerReset.swift of the Mac app. The pages here don't offer a reset yet, so none is ever unfinished.
struct ServerReset {
	enum Kind: Sendable {
		case settings, accounts, server
	}

	struct Contents: Equatable, Sendable {}

	struct Outcome: Sendable {
		var replaced: [URL] = []
		var unused: [URL] = []
		var errors: [any Error] = []
		var isStuck = false
		var isRunning = false
	}

	static let administrator = "admin"
	static let isUnfinished = false

	let contents = Contents()

	init(_ kind: Kind) throws { throw CocoaError(.featureUnsupported) }

	static func recover() throws -> Outcome? { nil }
	static func perform(_ kind: Kind, password: String?) -> Outcome { Outcome() }
}
