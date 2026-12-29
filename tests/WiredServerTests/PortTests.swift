import Foundation
import XCTest

@testable import WiredServerKit

/// What the Mac app leaves to its system, and is written for the others here.
final class PortTests: ServerAppTestCase {
	func testDefaultFiles() async throws {
		try WCInstaller.installDefaults()

		let manager = FileManager.default

		for name in ["files/Drop Box/.wired/type", "files/Uploads/.wired/type", "users", "groups", "news", "banlist"] {
			XCTAssertTrue(manager.fileExists(atPath: path(name)), name)
		}

		for (name, mode) in [("", 0o700), ("etc", 0o700), ("users", 0o600), ("etc/wired.conf", 0o600)] {
			XCTAssertEqual(try manager.attributesOfItem(atPath: path(name))[.posixPermissions] as? Int, mode, name)
		}
	}

	/// What was in the place of the data folder may belong to the user.
	func testOldFolderIsKept() async throws {
		for (number, name) in ["", " 2"].enumerated() {
			try FileManager.default.createDirectory(atPath: path(""), withIntermediateDirectories: true)
			try write("mine \(number)", to: "note")
			try WCInstaller.installDefaults()
			XCTAssertEqual(try String(contentsOfFile: WCDataPath() + ".old\(name)/note", encoding: .utf8), "mine \(number)")
			try FileManager.default.removeItem(atPath: WCDataPath())
		}
	}

	func testCertificateOfTheServer() async throws {
		let model = try await openModel()

		try await start(model)

		guard case .valid(let description, let fingerprint) = model.config.certificate else { return XCTFail("no certificate") }

		XCTAssertTrue(description.contains(/^(RSA, 2048|EC, (256|384)) bits, ./), description)
		XCTAssertEqual(fingerprint.count, "SHA-256: \n".count + 32 * 3 - 1)
	}

	func testDamagedCertificates() async throws {
		let model = try await openModel()

		try await start(model)

		let certificate = read("etc/certificate.pem")
		let lines = certificate.components(separatedBy: "\n")
		let begin = try XCTUnwrap(lines.firstIndex(of: "-----BEGIN CERTIFICATE-----")), end = try XCTUnwrap(lines.firstIndex(of: "-----END CERTIFICATE-----"))
		let data = try XCTUnwrap(Data(base64Encoded: lines[(begin + 1)..<end].joined()))

		// None of them may end the application.
		for count in 0..<data.count {
			XCTAssertNil(certificateFile(data.prefix(count)), "\(count) bytes")
		}

		for index in data.indices {
			var damaged = data

			damaged[index] ^= 0xFF
			_ = certificateFile(damaged)
		}

		XCTAssertEqual(certificateFile(data)?.fingerprint(), WCCertificate(contentsOfFile: path("etc/certificate.pem"))?.fingerprint())
	}

	private func certificateFile(_ data: Data) -> WCCertificate? {
		try? write("-----BEGIN CERTIFICATE-----\n\(data.base64EncodedString())\n-----END CERTIFICATE-----\n", to: "test.pem")

		return WCCertificate(contentsOfFile: path("test.pem"))
	}

	func testBanner() async throws {
		let model = try await openModel()
		let pictures = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "pictures")
		func banners() -> [String] {
			((try? FileManager.default.contentsOfDirectory(atPath: path(""))) ?? []).filter { $0.hasPrefix("banner-") }
		}

		let image = try XCTUnwrap(NSImage(contentsOf: pictures.appending(path: "banner.png")))

		XCTAssertEqual(image.size, NSSize(width: 400, height: 100))
		model.config.setBanner(image)
		XCTAssertEqual(model.config.banner?.size, NSSize(width: 128, height: 32), "as large as clients show it")
		XCTAssertEqual(banners().count, 1)
		XCTAssertTrue(read("etc/wired.conf").contains("banner = \(banners()[0])"))
		XCTAssertEqual(NSImage(contentsOfFile: path(banners()[0]))?.size, NSSize(width: 128, height: 32))

		model.config.clearBanner()
		XCTAssertEqual(banners(), [])
		XCTAssertNil(NSImage(contentsOfFile: path("users")), "no picture")
	}

	/// The desktop reads the command with rules of its own.
	func testCommandAtLogin() async throws {
		try WCInstaller.installDefaults()
		try WCSettings.shared().setLogFile(folder.path + "/a \"b\" $c `d` \\e 100%.log", lines: 0)
		try LoginItem.set(true)

		let line = try XCTUnwrap(try String(contentsOfFile: LoginItem.path, encoding: .utf8).split(separator: "\n").first { $0.hasPrefix("Exec=") })

		XCTAssertTrue(line.hasSuffix(#"/a \\"b\\" \\$c \\`d\\` \\\\e 100%%.log""#), String(line))
		XCTAssertFalse(LoginItem.isOutdated)
		try WCSettings.shared().setLogFile("wired.log", lines: 0)
		XCTAssertTrue(LoginItem.isOutdated)
		try LoginItem.set(false)
		XCTAssertFalse(LoginItem.isOn)
	}

	func testSizes() async {
		XCTAssertEqual(StatusModel.size(999), "999 bytes")
		XCTAssertEqual(StatusModel.size(1024), "1 KB")
		XCTAssertEqual(StatusModel.size(1536 * 1024), "1.5 MB")
		XCTAssertEqual(StatusModel.size(.max), "16,384 PB")
	}

	func testAddresses() async {
		XCTAssertEqual(ConfigModel.Tracker(url: "wiredtracker://user:x@tracker.example.com:2002/Chat?a").host, "tracker.example.com:2002")
		XCTAssertEqual(ConfigModel.Tracker(url: "wiredtracker://tracker.example.com/Regional/Asia").category, "Regional/Asia")
		XCTAssertEqual(ConfigModel.Tracker(url: "nonsense/x").host, "nonsense/x")
	}
}
