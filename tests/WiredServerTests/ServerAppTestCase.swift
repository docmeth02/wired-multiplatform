import Foundation
import WiredServerModel
import XCTest
#if os(Windows)
import CServer
import WinSDK
#else
import Glibc
#endif

@testable import WiredServerKit

/// Answers the dialogs, and keeps what was asked and reported.
@MainActor
final class TestPrompter: Prompter {
	/// The questions that are agreed to; all others are declined.
	var agreements: [Question] = []
	/// Given in this order; without one, the user cancels.
	var passwords: [String] = []
	private(set) var questions: [Question] = []
	private(set) var passwordRequests: [String] = []
	private(set) var refusedNames: [String] = []
	private(set) var errors: [NSError] = []

	func confirms(_ question: Question) -> Bool {
		questions.append(question)

		return agreements.contains(question)
	}

	func refuse(name: String) {
		refusedNames.append(name)
	}

	func password(forAdministrator name: String) -> String? {
		passwordRequests.append(name)

		return passwords.isEmpty ? nil : passwords.removeFirst()
	}

	func show(_ error: any Error) {
		errors.append(error as NSError)
	}
}

/// See the one of the Mac app. A data folder of its own for each test, whose server never uses the ports of a real one.
@MainActor
class ServerAppTestCase: XCTestCase {
	nonisolated static let commonFolder = FileManager.default.temporaryDirectory.appending(path: "WiredServerTest-\(UUID().uuidString)")

	private(set) var folder = commonFolder
	let prompter = TestPrompter()
	private var models: [ServerModel] = []

	nonisolated static func useFolder(_ url: URL) {
		#if os(Windows)
		_putenv_s(WCDataPathEnvironmentKey, url.path)
		#else
		setenv(WCDataPathEnvironmentKey, url.path, 1)
		#endif
		precondition(WCSettings.hasCustomDataPath())
	}

	#if os(Windows)
	/// Administrators whose session has all rights enabled, as with SSH, may write everywhere, also what is denied to everybody.
	private static let givesUpRights: Bool = {
		var token: HANDLE?

		guard OpenProcessToken(GetCurrentProcess(), DWORD(TOKEN_ADJUST_PRIVILEGES), &token) else { return false }

		defer { CloseHandle(token) }

		return ["SeBackupPrivilege", "SeRestorePrivilege"].allSatisfy { name in
			var privileges = TOKEN_PRIVILEGES()

			privileges.PrivilegeCount = 1

			return name.withCString(encodedAs: UTF16.self) { LookupPrivilegeValueW(nil, $0, &privileges.Privileges.Luid) }
				&& AdjustTokenPrivileges(token, false, &privileges, 0, nil, nil)
		}
	}()
	#endif

	override func setUp() async throws {
		#if os(Windows)
		XCTAssertTrue(Self.givesUpRights)
		#endif

		let name = UUID().uuidString

		folder = Self.commonFolder.appending(path: name)
		try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
		Self.useFolder(folder.appending(path: name))
		WCSettings.shared().reload()
	}

	override func tearDown() async throws {
		models.forEach {
			$0.status.stop()
			$0.log.stop()
		}

		if WCServer.shared().isRunning() {
			try WCServer.shared().stop()
		}

		chmod(path(""), 0o700)
		chmod(path("etc"), 0o700)
		try FileManager.default.removeItem(at: folder)
	}

	func path(_ name: String) -> String {
		WCExpandWiredPath(name)
	}

	func read(_ name: String) -> String {
		(try? String(contentsOfFile: path(name), encoding: .utf8)) ?? ""
	}

	func write(_ string: String, to name: String) throws {
		try string.write(toFile: path(name), atomically: true, encoding: .utf8)
	}

	func makeModel(oldInstallationPath: String? = nil) -> ServerModel {
		let model = ServerModel(prompter: prompter, oldInstallationPath: oldInstallationPath ?? folder.appending(path: "None").path)

		models.append(model)

		return model
	}

	/// The application after its first start, with a configuration that no real server uses.
	func openModel() async throws -> ServerModel {
		if !WCInstaller.isInstalled() {
			try WCInstaller.installDefaults()

			let port = try freePort()
			let config = try WCConfig(contentsOfFile: path("etc/wired.conf"))

			config.setString(String(port), forKey: "port")
			config.setString("127.0.0.1", forKey: "address")
			config.setString("no", forKey: "zeroconf")
			config.setString("", forKey: "tracker")
			try config.save()
		}

		let model = makeModel()

		model.open()
		XCTAssertTrue(model.isLoaded)

		return model
	}

	func wait(file: StaticString = #filePath, line: UInt = #line, until condition: @escaping () -> Bool) async throws {
		let deadline = ContinuousClock.now + .seconds(60)

		while !condition() {
			if ContinuousClock.now > deadline {
				XCTFail("timeout: \(prompter.errors)", file: file, line: line)

				throw CancellationError()
			}

			try await Task.sleep(for: .milliseconds(50))
		}
	}

	/// Starts the server after setting the password of the administrator, if it has none.
	func start(_ model: ServerModel) async throws {
		prompter.passwords = ["secret"]
		model.startOrStop()
		try await wait { model.progress == nil && model.status.isRunning }
	}

	/// A port whose next one is free as well, below those that the system hands out by itself. Both are reserved until this
	/// process ends, in the same way as `reserve_ports()` in harness.py does it.
	#if os(Windows)
	func freePort() throws -> Int {
		while true {
			let port = 2 * Int.random(in: 16_000..<22_500)

			// The tests of the server and other processes with these know nothing of it, but have ports of their own.
			let reservation = "wired-server-tests-\(port)".withCString(encodedAs: UTF16.self) { CreateMutexW(nil, true, $0) }

			if reservation != nil, GetLastError() != ERROR_ALREADY_EXISTS,
				!wired_is_port_in_use(Int32(port)), !wired_is_port_in_use(Int32(port + 1)) { return port }

			CloseHandle(reservation)
		}
	}
	#else
	func freePort() throws -> Int {
		func isFree(_ port: Int) -> Bool {
			let descriptor = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
			var address = sockaddr_in()

			address.sin_family = sa_family_t(AF_INET)
			address.sin_port = in_port_t(port).bigEndian
			address.sin_addr.s_addr = in_addr_t(0x7F00_0001).bigEndian

			defer { close(descriptor) }

			return withUnsafePointer(to: &address) { pointer in
				pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
					Glibc.bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0
				}
			}
		}

		let reservations = FileManager.default.temporaryDirectory.appending(path: "wired-integration-ports-\(getuid())")

		try FileManager.default.createDirectory(at: reservations, withIntermediateDirectories: true)

		while true {
			let port = 2 * Int.random(in: 16_000..<22_500)
			let reservation = open(reservations.appending(path: String(port)).path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)

			guard reservation >= 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }

			guard flock(reservation, LOCK_EX | LOCK_NB) == 0 else {
				close(reservation)

				continue
			}

			if isFree(port), isFree(port + 1) { return port }

			close(reservation)
		}
	}
	#endif
}

#if os(Windows)
/// Only whether the user can change a file, or what is in a folder.
@discardableResult
func chmod(_ path: String, _ mode: Int) -> Int32 {
	let process = Process()

	process.executableURL = URL(filePath: "C:/Windows/System32/icacls.exe")
	process.arguments = [path.replacing("/", with: "\\")] + (mode & 0o200 == 0 ? ["/deny", "*S-1-1-0:(WD,AD,DC)"] : ["/remove:d", "*S-1-1-0"])
	process.standardOutput = FileHandle.nullDevice
	process.standardError = FileHandle.nullDevice
	try? process.run()
	process.waitUntilExit()

	return process.terminationStatus
}

// The shared tests lock a folder as the server does it, which is a file in it here.
let O_CLOEXEC: Int32 = 0, LOCK_EX: Int32 = 0

func open(_ folder: String, _ flags: Int32) -> Int32 { wired_lock_folder("/" + folder) }

@discardableResult
func flock(_ descriptor: Int32, _ operation: Int32) -> Int32 { descriptor < 0 ? -1 : 0 }
#endif

/// The job of the Mac app, in the words of its tests.
struct WCLaunchAgent {
	static func shared() -> WCLaunchAgent { WCLaunchAgent() }

	func loginPath() -> String { LoginItem.path }
	func isOutdated() -> Bool { LoginItem.isOutdated }
}

extension LogModel {
	/// As the text view of the Mac app has it.
	var string: String { lines.map { $0.text + "\n" }.joined() }
}
