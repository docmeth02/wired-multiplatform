import Foundation
import XCTest
#if os(Windows)
import WinSDK
#endif

@testable import WiredServerKit

/// What the Mac app leaves to its system, and is written for the others here.
final class PortTests: ServerAppTestCase {
	func testDefaultFiles() async throws {
		try WCInstaller.installDefaults()

		let manager = FileManager.default

		for name in ["files/Drop Box/.wired/type", "files/Uploads/.wired/type", "users", "groups", "news", "banlist"] {
			XCTAssertTrue(manager.fileExists(atPath: path(name)), name)
		}

		#if !os(Windows)
		for (name, mode) in [("", 0o700), ("etc", 0o700), ("users", 0o600), ("etc/wired.conf", 0o600)] {
			XCTAssertEqual(try manager.attributesOfItem(atPath: path(name))[.posixPermissions] as? Int, mode, name)
		}
		#endif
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

		XCTAssertEqual(try XCTUnwrap(certificateFile(data)).fingerprint(), try XCTUnwrap(WCCertificate(contentsOfFile: path("etc/certificate.pem"))).fingerprint())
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

	#if os(Windows)
	/// The registry is that of the user, but not the key that Windows reads.
	func testCommandAtLogin() async throws {
		let key = #"Software\WiredServerTests-"# + UUID().uuidString

		defer { _ = key.withCString(encodedAs: UTF16.self) { RegDeleteKeyW(HKEY_CURRENT_USER, $0) } }

		XCTAssertNil(LoginItem.registered(in: key))
		try LoginItem.register(#""C:\a b\wired.exe" ü"#, in: key)
		XCTAssertEqual(LoginItem.registered(in: key), #""C:\a b\wired.exe" ü"#)
		try LoginItem.register(nil, in: key)
		try LoginItem.register(nil, in: key)
		XCTAssertNil(LoginItem.registered(in: key))

		XCTAssertEqual(LoginItem.quoted(#"C:\a b"#), #""C:\a b""#)
		XCTAssertEqual(LoginItem.quoted(#"C:\a\"#), #""C:\a\\""#)
		XCTAssertEqual(LoginItem.quoted(#"a\"b"#), #""a\\\"b""#)
	}

	/// The same file has the same name for the lock, whatever the path to it looks like.
	func testPaths() async throws {
		try WCInstaller.installDefaults()
		XCTAssertEqual(WCExpandWiredPath(#"C:\Folder\file"#), "C:/Folder/file")
		XCTAssertEqual(WCExpandWiredPath(#"etc\wired.conf"#), path("etc/wired.conf"))
		XCTAssertEqual(try StoredFile.folder(of: path("ETC/Wired.conf")), try StoredFile.folder(of: path("etc/wired.conf")))
		XCTAssertEqual(try StoredFile.folder(of: path("etc/new")), try StoredFile.folder(of: path("etc/wired.conf")))

		let lock = try StoredFile.Lock(folder: path("etc"), until: Date())

		XCTAssertThrowsError(try StoredFile.Lock(folder: path("ETC"), until: Date())) { XCTAssertTrue($0 is StoredFile.Locked) }
		lock.unlock()
		try StoredFile.Lock(folder: path("etc"), until: Date()).unlock()
	}
	#else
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

		// It must not become a line of its own.
		try WCSettings.shared().setLogFile(folder.path + "/a\nExec=b", lines: 0)
		XCTAssertThrowsError(try LoginItem.set(true))
		XCTAssertFalse(LoginItem.isOn)
	}
	#endif

	func testSharedFolders() async throws {
		let model = try await openModel()
		let files = try XCTUnwrap(model.config.filesPath), music = folder.path + "/Music"
		let folders = SharedFolders()

		try FileManager.default.createDirectory(atPath: music + "/Album", withIntermediateDirectories: true)
		folders.read(in: files)
		XCTAssertEqual(folders.links, [])
		try folders.add(music, in: files)
		try folders.add(music, in: files)
		XCTAssertEqual(folders.links.map(\.name), ["Music", "Music 2"])
		XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: files + "/Music"), ["Album"])

		// These would contain themselves, are missing or no folders.
		for path in [files, files + "/Uploads", folder.path, "/", files + "/Drop Box/../Uploads", music + "/missing", path("users")] {
			XCTAssertThrowsError(try folders.add(path, in: files), path)
		}

		try folders.remove(folders.links[0])
		XCTAssertEqual(folders.links.map(\.name), ["Music 2"])
		XCTAssertThrowsError(try folders.remove(SharedFolders.Link(name: "Uploads", target: "")), "no link")
		XCTAssertTrue(FileManager.default.fileExists(atPath: files + "/Uploads"))
		XCTAssertTrue(FileManager.default.fileExists(atPath: music + "/Album"), "the folder itself stays")

		// One that is gone can be removed too.
		try FileManager.default.removeItem(atPath: music)
		folders.read(in: files)
		try folders.remove(try XCTUnwrap(folders.links.first))
		XCTAssertEqual(folders.links, [])
	}

	func testKeepingAwake() async throws {
		try WCInstaller.installDefaults()
		XCTAssertFalse(KeepAwake.isOn)
		try KeepAwake.set(true)
		XCTAssertTrue(FileManager.default.fileExists(atPath: path("keep-awake")))
		try KeepAwake.set(false)
		try KeepAwake.set(false)
		XCTAssertFalse(KeepAwake.isOn)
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
