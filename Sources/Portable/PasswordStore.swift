import CPasswords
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

/// The passwords that the system keeps. It may ask the user, so it blocks a thread of its own.
struct Keychain: PasswordStore {
	let service: String

	private struct Item: Codable {
		var owner: String
		var password: String
	}

	/// Returns an empty string if there is no password.
	func password(for bookmark: Bookmark) async throws -> String {
		do {
			return try await read(bookmark)
		} catch is KeychainError where bookmark.loginOrGuest == Credentials.guest {
			// Guests hardly ever have one, and not every Linux desktop has a keyring.
			return ""
		}
	}

	private func read(_ bookmark: Bookmark) async throws -> String {
		try await runInThread {
			guard let secret = try call({ wired_passwords_read(service, bookmark.id.uuidString, &$0) }) else { return "" }

			defer { free(secret) }

			// Also if it is unknown whom the password is for, it must not go to a server.
			guard let item = try? JSONDecoder().decode(Item.self, from: Data(String(cString: secret).utf8)),
				item.owner == bookmark.passwordOwner else { return "" }

			return item.password
		}
	}

	/// An empty password removes the item.
	func setPassword(_ password: String, for bookmark: Bookmark) async throws {
		try await runInThread {
			let name = bookmark.id.uuidString

			guard !password.isEmpty else {
				_ = try call { wired_passwords_remove(service, name, &$0) }

				return
			}

			let item = try JSONEncoder().encode(Item(owner: bookmark.passwordOwner, password: password))

			_ = try call { wired_passwords_write(service, name, bookmark.label, String(decoding: item, as: UTF8.self), &$0) }
		}
	}

	/// The functions set a reason if they fail, which is empty if there is nothing to add.
	private func call<Result>(_ function: (inout UnsafeMutablePointer<CChar>?) -> Result) throws -> Result {
		var reason: UnsafeMutablePointer<CChar>?
		let result = function(&reason)

		guard let reason else { return result }

		defer { free(reason) }

		let text = String(cString: reason).trimmingCharacters(in: .whitespacesAndNewlines)

		throw KeychainError(failureReason: text.isEmpty ? nil : text)
	}
}
