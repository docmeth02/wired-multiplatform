import CWired
import Foundation
import os

/// How a connection is encrypted.
struct LinkSecurity: Equatable, Sendable {
	var protocolVersion: String
	var cipher: String
	var cipherBits: UInt
	var certificateType: String
	var certificateBits: UInt
	var certificateHost: String
	/// The SHA-256 fingerprint of the certificate.
	var fingerprint: String
}

/// The counterpart of Link/Socket.swift, straight on libwired instead of the Objective-C class around it.
final class Socket: Sendable {
	private struct State: @unchecked Sendable {
		/// The last one is in use. Another thread may be closing one before, so all are released at the end.
		var sockets: [OpaquePointer] = []
		var isClosed = false

		var socket: OpaquePointer? { sockets.last }
	}

	private static let connectTimeout: TimeInterval = 30
	private static let writeTimeout: TimeInterval = 5
	private static let wired2Port = 4871
	static let start: Void = {
		#if os(Linux)
		// Writing to a connection that the server has closed would end the program.
		signal(SIGPIPE, SIG_IGN)
		#endif
		wi_initialize()
	}()

	// TepUI's lock has no init(uncheckedState:).
	private nonisolated(unsafe) let state = OSAllocatedUnfairLock(initialState: State())

	init() {
		Self.start
	}

	deinit {
		withLibwired {
			for socket in state.withLockUnchecked({ $0.sockets }) {
				wi_release(UnsafeMutableRawPointer(socket))
			}
		}
	}

	func connect(to address: ServerAddress) throws(LinkError) -> LinkSecurity {
		try withLibwired { () throws(LinkError) in
			let socket = try open(address)
			let tls = wi_socket_tls_init_with_type(wi_socket_tls_alloc(), WI_SOCKET_TLS_CLIENT)
			defer { wi_release(UnsafeMutableRawPointer(tls)) }

			_ = wi_socket_tls_set_ciphers(tls, wi_string_with_cstring("HIGH"))

			guard wi_socket_connect_tls(socket, tls, Self.connectTimeout) != 0 else {
				throw address.port == Self.wired2Port ? .wired2Server : .notConnected(Self.lastError())
			}

			let fingerprint = Self.string(wi_socket_certificate_fingerprint(socket))

			guard !fingerprint.isEmpty else { throw .certificateMissing }

			return LinkSecurity(protocolVersion: Self.string(wi_socket_cipher_version(socket)).printableLine,
				cipher: Self.string(wi_socket_cipher_name(socket)).printableLine, cipherBits: UInt(wi_socket_cipher_bits(socket)),
				certificateType: Self.string(wi_socket_certificate_name(socket)).printableLine,
				certificateBits: UInt(wi_socket_certificate_bits(socket)),
				certificateHost: Self.string(wi_socket_certificate_hostname(socket)).printableLine, fingerprint: fingerprint)
		}
	}

	private func open(_ address: ServerAddress) throws(LinkError) -> OpaquePointer {
		let host = wi_host_with_string(wi_string_with_cstring(address.host))

		guard let resolved = wi_host_address(host) else {
			throw .notConnected(String(localized: "There is no server with this name, or the network is not available."))
		}

		wi_address_set_port(resolved, wi_uinteger_t(address.port))

		guard let socket = wi_socket_init_with_address(wi_socket_alloc(), resolved, WI_SOCKET_TCP) else {
			throw .notConnected(Self.lastError())
		}

		guard use(socket) else { throw .notConnected("") }

		wi_socket_set_interactive(socket, 1)

		guard wi_socket_connect(socket, Self.connectTimeout) != 0 else {
			let reason = Self.lastError()
			let wasRefused = wi_error_domain() == WI_ERROR_DOMAIN_ERRNO && Int32(wi_error_code()) == ECONNREFUSED

			throw wasRefused && isWired2Server(resolved) ? .wired2Server : .notConnected(reason)
		}

		return socket
	}

	/// Whether something listens on the port of Wired 2.0, on a computer that has no Wired 1.x server.
	private func isWired2Server(_ address: OpaquePointer) -> Bool {
		wi_address_set_port(address, wi_uinteger_t(Self.wired2Port))

		guard let socket = wi_socket_init_with_address(wi_socket_alloc(), address, WI_SOCKET_TCP), use(socket) else { return false }

		return wi_socket_connect(socket, 5) != 0
	}

	private func use(_ socket: OpaquePointer) -> Bool {
		state.withLockUnchecked { state in
			state.sockets.append(socket)

			return !state.isClosed
		}
	}

	func read(atMost maximumCount: Int = 16 * 1024, timeout: TimeInterval = 0) throws(LinkError) -> Data? {
		try withLibwired { () throws(LinkError) -> Data? in
			guard let socket = state.withLockUnchecked({ $0.socket }) else { return nil }

			var data = Data(count: maximumCount)
			let count = data.withUnsafeMutableBytes { Int(wi_socket_read_buffer(socket, timeout, $0.baseAddress, $0.count)) }

			guard count >= 0 else { throw .lost(Self.lastError()) }

			return count == 0 ? nil : data.prefix(count)
		}
	}

	/// Whether the server has said that it ends the connection. Not all servers do that.
	var isEndedByServer: Bool {
		withLibwired {
			state.withLockUnchecked { $0.socket }.map { wi_socket_is_ended_by_peer($0) != 0 } ?? false
		}
	}

	func write(_ string: String) {
		try? write(Data(string.utf8), timeout: Self.writeTimeout)
	}

	func write(_ data: Data, timeout: TimeInterval) throws(LinkError) {
		try withLibwired { () throws(LinkError) in
			guard let socket = state.withLockUnchecked({ $0.socket }) else { throw .closedByServer }

			let count = data.withUnsafeBytes { Int(wi_socket_write_buffer(socket, timeout, $0.baseAddress, $0.count)) }

			guard count == data.count else { throw count == 0 ? .closedByServer : .lost(Self.lastError()) }
		}
	}

	func close() {
		withLibwired {
			let socket = state.withLockUnchecked { state in
				state.isClosed = true

				return state.socket
			}

			if let socket {
				wi_socket_close(socket)
			}
		}
	}

	private static func string(_ string: OpaquePointer?) -> String {
		string.flatMap { wi_string_cstring($0) }.map { String(cString: $0) } ?? ""
	}

	/// The last error of libwired, whose own messages are only in English. They are added where nothing else says what is wrong.
	private static func lastError() -> String {
		let message = string(wi_error_string()).printableLine

		return switch (wi_error_domain(), Int32(wi_error_code())) {
		case (WI_ERROR_DOMAIN_ERRNO, ECONNREFUSED):
			String(localized: "The server refused the connection. Perhaps it is not running, or uses another port.")
		case (WI_ERROR_DOMAIN_ERRNO, ETIMEDOUT):
			String(localized: "The server did not answer in time.")
		case (WI_ERROR_DOMAIN_ERRNO, EHOSTUNREACH), (WI_ERROR_DOMAIN_ERRNO, ENETUNREACH), (WI_ERROR_DOMAIN_ERRNO, ENETDOWN):
			String(localized: "The server can't be reached from this network.")
		case (WI_ERROR_DOMAIN_ERRNO, ECONNRESET), (WI_ERROR_DOMAIN_ERRNO, EPIPE), (WI_ERROR_DOMAIN_ERRNO, ECONNABORTED):
			String(localized: "The server has unexpectedly disconnected.")
		case (WI_ERROR_DOMAIN_OPENSSL, _), (WI_ERROR_DOMAIN_OPENSSL_SSL, _):
			String(localized: "The encryption of the connection failed (\(message)).")
		default:
			String(localized: "An unexpected error occurred (\(message)).")
		}
	}
}

/// libwired needs to know the threads that use it, and a pool in each.
func withLibwired<Result, Failure>(_ body: () throws(Failure) -> Result) throws(Failure) -> Result {
	let isKnown = wi_thread_current_thread() != nil

	if !isKnown {
		wi_thread_enter_thread()
	}

	let pool = wi_pool_init(wi_pool_alloc())

	defer {
		wi_release(UnsafeMutableRawPointer(pool))

		if !isKnown {
			wi_thread_exit_thread()
		}
	}

	return try body()
}
