import CServer
import Foundation
import Glibc

/// The server and the helper that runs it, see Sources/ServerAgent/linux.c.
enum ServerProcess {
	enum Command: String {
		case stop = "t", reload = "h", register = "r", index = "i"
	}

	static let executable = StoredFile.programFolder.appending(path: "wired")
	static let agent = StoredFile.programFolder.appending(path: "wired-server-agent")

	private static func ask(_ letter: String) throws -> String {
		var answer = [CChar](repeating: 0, count: 256)

		guard wired_agent_ask(WCDataPath(), CChar(letter.utf8.first!), &answer, answer.count) == 0 else {
			throw serverError(String(cString: strerror(errno)), "")
		}

		return String(cString: answer)
	}

	/// The process with its port, which is 0 until it listens, and the program it was started from.
	private static func state() -> (port: Int, program: String)? {
		guard let fields = (try? ask("?"))?.split(separator: " "), fields.count == 3, let port = Int(fields[1]) else { return nil }

		return (port, String(fields[2]))
	}

	static func find() -> (port: Int, program: String)? { state() }

	static func send(_ command: Command) throws {
		let answer = try ask(command.rawValue)

		if answer != "ok" { throw serverError(answer, "") }
	}

	static func start(_ arguments: [String]) throws {
		let process = Process(), pipe = Pipe()

		process.executableURL = agent
		process.arguments = [WCDataPath(), executable.path] + arguments
		process.standardInput = FileHandle.nullDevice
		process.standardOutput = FileHandle.nullDevice
		process.standardError = pipe
		try process.run()

		// The agent closes it when it goes to the background.
		let data = pipe.fileHandleForReading.readDataToEndOfFile()

		process.waitUntilExit()

		if process.terminationStatus != 0 {
			throw serverError(String(localized: "The server could not be started"),
				String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
		}
	}

	/// Why it ended without a word in the log.
	static func lastResult() -> String {
		let result = (try? StoredFile.read(WCDataPath() + "/agent.result")).map { String(decoding: $0, as: UTF8.self) } ?? ""
		let fields = result.split(whereSeparator: \.isWhitespace)

		guard fields.count == 2, let number = Int32(fields[1]) else { return String(localized: "unknown") }

		return switch fields[0] {
		case "start": String(cString: strerror(number))
		case "signal": String(cString: strsignal(number))
		default: "exit \(number)"
		}
	}

	static func isOutdated() -> Bool {
		var information = stat()

		guard let program = state()?.program, stat(executable.path, &information) == 0 else { return false }

		return program != "\(information.st_dev):\(information.st_ino)"
	}

	/// The server shares its port with any other process that allows it, so it would not notice by itself.
	static func isPortInUse(_ port: Int32) -> Bool {
		func test(_ family: Int32, _ use: (Int32) -> Bool) -> Bool {
			let descriptor = socket(family, Int32(SOCK_STREAM.rawValue), 0)

			defer { close(descriptor) }

			return descriptor >= 0 && use(descriptor)
		}

		func call(_ address: some Any, _ body: (UnsafePointer<sockaddr>, socklen_t) -> Int32) -> Int32 {
			withUnsafeBytes(of: address) { body($0.baseAddress!.assumingMemoryBound(to: sockaddr.self), socklen_t($0.count)) }
		}

		let number = in_port_t(port).bigEndian
		var address = sockaddr_in(), address6 = sockaddr_in6()

		address.sin_family = sa_family_t(AF_INET)
		address.sin_port = number
		address.sin_addr.s_addr = in_addr_t(0x7F00_0001).bigEndian
		address6.sin6_family = sa_family_t(AF_INET6)
		address6.sin6_port = number

		return test(AF_INET) { descriptor in
			call(address) { connect(descriptor, $0, $1) } == 0
		} || test(AF_INET6) { descriptor in
			var on: Int32 = 1

			setsockopt(descriptor, SOL_SOCKET, SO_REUSEADDR, &on, socklen_t(MemoryLayout<Int32>.size))

			return call(address6) { bind(descriptor, $0, $1) } < 0 && errno == EADDRINUSE
		}
	}
}
