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
		var socket: OpaquePointer?
		var isClosed = false
	}

	private static let connectTimeout: TimeInterval = 30
	private static let writeTimeout: TimeInterval = 5
	private static let wired2Port = 4871
	private static let start: Void = wi_initialize()

	// TepUI's lock has no init(uncheckedState:).
	private nonisolated(unsafe) let state = OSAllocatedUnfairLock(initialState: State())

	init() {
		Self.start
	}

	deinit {
		withLibwired {
			if let socket = state.withLockUnchecked({ $0.socket }) {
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

		guard let resolved = wi_host_address(host) else { throw .notConnected(Self.lastError()) }

		wi_address_set_port(resolved, wi_uinteger_t(address.port))

		guard let socket = wi_socket_init_with_address(wi_socket_alloc(), resolved, WI_SOCKET_TCP) else {
			throw .notConnected(Self.lastError())
		}

		guard use(socket) else { throw .notConnected("") }

		wi_socket_set_interactive(socket, 1)

		guard wi_socket_connect(socket, Self.connectTimeout) != 0 else { throw .notConnected(Self.lastError()) }

		return socket
	}

	private func use(_ socket: OpaquePointer) -> Bool {
		state.withLockUnchecked { state in
			state.socket = socket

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

	private static func lastError() -> String {
		string(wi_error_string())
	}
}

/// libwired needs to know the threads that use it, and a pool in each.
private func withLibwired<Result, Failure>(_ body: () throws(Failure) -> Result) throws(Failure) -> Result {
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
