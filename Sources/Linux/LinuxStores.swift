import Foundation

/// The counterpart of Link/CertificateStore.swift, which uses the preferences of macOS. This keeps the certificates in a file.
actor CertificateStore {
	private let url: URL

	init(applicationID: String) {
		let base = ProcessInfo.processInfo.environment["XDG_CONFIG_HOME"].map { URL(filePath: $0) }
			?? FileManager.default.homeDirectoryForCurrentUser.appending(path: ".config")

		url = base.appending(path: applicationID).appending(path: "certificates.json")
	}

	func check(_ fingerprint: String, of address: ServerAddress) throws(LinkError) -> Bool {
		guard let known = try fingerprints()[address.key] else {
			try save(fingerprint, of: address)

			return true
		}

		guard known == fingerprint else {
			throw .certificateChanged(CertificateChange(address: address, knownFingerprint: known, newFingerprint: fingerprint))
		}

		return false
	}

	func accept(_ change: CertificateChange) throws(LinkError) {
		try save(change.newFingerprint, of: change.address)
	}

	func add(_ certificates: [ServerAddress: String]) throws(LinkError) {
		for (address, fingerprint) in certificates where try fingerprints()[address.key] == nil {
			try save(fingerprint, of: address)
		}
	}

	private func save(_ fingerprint: String, of address: ServerAddress) throws(LinkError) {
		let changed = try fingerprints().merging([address.key: fingerprint]) { $1 }

		do {
			try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
			try JSONEncoder().encode(changed).write(to: url, options: .atomic)
		} catch {
			throw .certificatesNotAccessible
		}
	}

	private func fingerprints() throws(LinkError) -> [String: String] {
		guard FileManager.default.fileExists(atPath: url.path) else { return [:] }
		guard let data = try? Data(contentsOf: url), let fingerprints = try? JSONDecoder().decode([String: String].self, from: data) else {
			throw .certificatesNotAccessible
		}

		return fingerprints
	}
}

/// See Link/ServiceBrowser.swift. Linux would need Avahi for a real one.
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

/// See Model/PasswordStore.swift. Linux would need libsecret for a real one.
protocol PasswordStore: Sendable {
	func password(for bookmark: Bookmark) async throws -> String
	func setPassword(_ password: String, for bookmark: Bookmark) async throws
}

struct KeychainTimeout: LocalizedError {}

struct KeychainError: LocalizedError {
	var errorDescription: String? { String(localized: "Keychain Not Available") }
}

struct BonjourBrowser: ServiceBrowser {
	func servers() -> AsyncStream<[LocalServer]> { AsyncStream { $0.finish() } }
	func address(of server: LocalServer) async throws -> ServerAddress { throw LinkError.notConnected("") }
}
