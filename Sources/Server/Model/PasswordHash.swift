import CryptoExtras
import CryptoKit
import Foundation

/// Clients send the SHA-1 digest, which is as good as the password, so the file holds a slow, salted hash of it. The format is
/// that of wired/wired/passwords.c.
enum PasswordHash {
	private static let iterations = 600_000
	private static let saltSize = 16
	private static let hashSize = 32

	static func token(of password: String) -> String {
		Insecure.SHA1.hash(data: Data(password.utf8)).map { String(format: "%02x", $0) }.joined()
	}

	static func string(of password: String) -> String {
		var generator = SystemRandomNumberGenerator()
		let salt = Data((0..<saltSize).map { _ in UInt8.random(in: .min ... .max, using: &generator) })
		// It only fails for sizes that make no sense.
		let key = try! KDF.Insecure.PBKDF2.deriveKey(from: Data(token(of: password).utf8), salt: salt, using: .sha256,
			outputByteCount: hashSize, rounds: iterations)
		let hash = key.withUnsafeBytes { Data($0) }

		return "$pbkdf2-sha256$i=\(iterations)$\(salt.base64EncodedString())$\(hash.base64EncodedString())"
	}
}
