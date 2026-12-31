import Foundation

/// See Model/PasswordStore.swift. Each password belongs to the server and login that the bookmark had when it was saved.
protocol PasswordStore: Sendable {
	func password(for bookmark: Bookmark) async throws -> String
	func setPassword(_ password: String, for bookmark: Bookmark) async throws
}

struct KeychainError: LocalizedError {
	var failureReason: String?

	var errorDescription: String? { String(localized: "Keychain Not Available") }
}

struct KeychainTimeout: LocalizedError {
	var errorDescription: String? { String(localized: "Keychain Not Available") }
	var failureReason: String? { String(localized: "The keychain did not answer in time.") }
}
