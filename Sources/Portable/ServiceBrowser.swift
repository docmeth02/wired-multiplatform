import CWired
import Foundation

/// See Link/ServiceBrowser.swift.
struct LocalServer: Hashable, Identifiable, Sendable {
	var name: String
	var domain: String

	var id: Self { self }
}

@MainActor
protocol ServiceBrowser {
	func servers() -> AsyncStream<[LocalServer]>
	func address(of server: LocalServer) async throws -> ServerAddress
}

/// Asks the local network itself (RFC 6762), because not every system has a service for that. The answers come straight to
/// the port that asked, so nobody hears when a server leaves: one that no longer answers is gone.
struct BonjourBrowser: ServiceBrowser {
	private nonisolated static let type: NameMessage.Name = ["_wired", "_tcp", "local"]
	/// Anybody on the network can announce names.
	private nonisolated static let maximumServers = 1000
	/// Seconds until each question. The last one is repeated.
	private nonisolated static let pauses: [TimeInterval] = [1, 2, 4, 10]
	private nonisolated static let timeWithoutAnswer: TimeInterval = 35
	private nonisolated static let resolutionTime: TimeInterval = 10

	func servers() -> AsyncStream<[LocalServer]> {
		let (stream, continuation) = AsyncStream<[LocalServer]>.makeStream(bufferingPolicy: .bufferingNewest(1))
		let search = Task {
			try? await runInThread { (cancellation: Cancellation) in
				try Self.search(until: cancellation, tell: { continuation.yield($0) })
			}
		}

		continuation.onTermination = { _ in search.cancel() }

		return stream
	}

	func address(of server: LocalServer) async throws -> ServerAddress {
		try await runInThread { (cancellation: Cancellation) in
			try Self.address(of: [server.name] + Self.type, until: cancellation)
		}
	}

	private nonisolated static func search(until cancellation: Cancellation, tell: ([LocalServer]) -> Void) throws {
		let questions = Questions()
		var pauses = Self.pauses[...]
		var lastSeen: [LocalServer: TimeInterval] = [:]
		var nextQuestion = now

		while true {
			try cancellation.check()

			if now >= nextQuestion {
				questions.ask(type, .pointer)
				nextQuestion = now + pauses.first!
				pauses = pauses.count > 1 ? pauses.dropFirst() : pauses
			}

			let before = Set(lastSeen.keys)

			for case .pointer(let name) in questions.answers().filter({ $0.name.isSame(as: type) }).map(\.value) {
				guard name.count == type.count + 1, name.dropFirst().map({ $0 }).isSame(as: type) else { continue }

				let server = LocalServer(name: name[0], domain: type.last!)

				if lastSeen[server] != nil || lastSeen.count < maximumServers {
					lastSeen[server] = now
				}
			}

			lastSeen = lastSeen.filter { $0.value > now - timeWithoutAnswer }

			if Set(lastSeen.keys) != before {
				tell(Array(lastSeen.keys))
			}
		}
	}

	private nonisolated static func address(of service: NameMessage.Name, until cancellation: Cancellation) throws -> ServerAddress {
		let questions = Questions()
		let end = now + resolutionTime
		var nextQuestion = now
		var place: (host: NameMessage.Name, port: Int)?

		while now < end {
			try cancellation.check()

			if now >= nextQuestion {
				questions.ask(place?.host ?? service, place == nil ? .service : .address)
				nextQuestion = now + 1
			}

			let answers = questions.answers()

			for case .service(let host, let port) in answers.filter({ $0.name.isSame(as: service) }).map(\.value) where place == nil {
				let name = host.joined(separator: ".")

				// The certificate is remembered for the name, but not every system finds those of the local network.
				if isFound(name), let address = ServerAddress("\(name):\(port)") {
					return address
				}

				place = (host, port)
				nextQuestion = now
			}

			for case .address(let number) in answers.filter({ $0.name.isSame(as: place?.host ?? []) }).map(\.value) {
				if let port = place?.port, let address = ServerAddress("\(number):\(port)") {
					return address
				}
			}
		}

		throw LinkError.notConnected(String(localized: "The server could not be found on the network."))
	}

	private nonisolated static func isFound(_ host: String) -> Bool {
		withLibwired { wi_host_address(wi_host_with_string(wi_string_with_cstring(host))) != nil }
	}

	/// Goes on evenly when somebody sets the clock.
	private nonisolated static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
}

/// The socket for questions to the whole network.
private final class Questions {
	private static let group = "224.0.0.251"
	private static let port: wi_uinteger_t = 5353
	private static let maximumLength = 9000
	/// How long to wait for an answer before looking whether there is something else to do.
	private static let pause: TimeInterval = 0.25

	private let socket: OpaquePointer?

	init() {
		Socket.start

		socket = withLibwired {
			guard let address = wi_host_address(wi_host_with_string(wi_string_with_cstring(Self.group))) else { return nil }

			wi_address_set_port(address, Self.port)

			guard let socket = wi_socket_init_with_address(wi_socket_alloc(), address, WI_SOCKET_UDP) else { return nil }

			wi_socket_set_direction(socket, wi_uinteger_t(WI_SOCKET_READ.rawValue))

			return socket
		}
	}

	deinit {
		withLibwired {
			if let socket {
				wi_release(UnsafeMutableRawPointer(socket))
			}
		}
	}

	func ask(_ name: NameMessage.Name, _ type: NameMessage.RecordType) {
		guard let socket, let question = NameMessage.question(name, type) else { return }

		withLibwired {
			_ = question.withUnsafeBytes { wi_socket_sendto_buffer(socket, $0.baseAddress?.assumingMemoryBound(to: CChar.self), $0.count) }
		}
	}

	/// What one message says, or nothing after a moment.
	func answers() -> [NameMessage.Record] {
		withLibwired {
			guard let socket, wi_socket_wait(socket, Self.pause) == WI_SOCKET_READY else {
				// Without a network this must not go round and round.
				if socket == nil { Thread.sleep(forTimeInterval: Self.pause) }

				return []
			}

			var data = Data(count: Self.maximumLength)
			var sender: OpaquePointer?
			let count = data.withUnsafeMutableBytes {
				Int(wi_socket_recvfrom(socket, $0.baseAddress?.assumingMemoryBound(to: CChar.self), $0.count, &sender))
			}

			guard count > 0 else {
				Thread.sleep(forTimeInterval: Self.pause)

				return []
			}

			return NameMessage(data.prefix(count))?.records ?? []
		}
	}
}
