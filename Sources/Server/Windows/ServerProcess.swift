import CServer
import Foundation
import ucrt

/// The server and the helper that runs it, see Sources/ServerAgent/windows.c.
enum ServerProcess {
	enum Command: String {
		case stop = "t", reload = "h", register = "r", index = "i"
	}

	static let executable = StoredFile.programFolder.appending(path: "wired.exe")
	static let agent = StoredFile.programFolder.appending(path: "wired-server-agent.exe")

	private static func ask(_ letter: String) throws -> String {
		var answer = [CChar](repeating: 0, count: 256)

		guard wired_agent_ask(WCDataPath(), CChar(letter.utf8.first!), &answer, answer.count) == 0 else {
			throw serverError(String(cString: strerror(errno)), "")
		}

		return String(cString: answer)
	}

	/// The process with its port, which is 0 until it listens, and the program it was started from.
	static func find() -> (port: Int, program: String)? {
		guard let fields = (try? ask("?"))?.split(separator: " "), fields.count == 3, let port = Int(fields[1]) else { return nil }

		return (port, String(fields[2]))
	}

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

		// The agent goes on running, and closes it as soon as it can be reached. Otherwise there is the reason.
		let data = pipe.fileHandleForReading.readDataToEndOfFile()

		if !data.isEmpty {
			throw serverError(String(localized: "The server could not be started"),
				String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
		}
	}

	/// Why it ended without a word in the log.
	static func lastResult() -> String {
		let result = (try? StoredFile.read(WCDataPath() + "/agent.result")).map { String(decoding: $0, as: UTF8.self) } ?? ""
		let fields = result.split(whereSeparator: \.isWhitespace)

		guard fields.count == 2, let number = UInt32(fields[1]) else { return String(localized: "unknown") }

		switch fields[0] {
		case "start":
			let text = wired_error_text(number)

			defer { free(text) }

			return text.map { String(cString: $0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? "\(number)"
		case "crash": return "0x" + String(number, radix: 16, uppercase: true)
		default: return "exit \(number)"
		}
	}

	static func isOutdated() -> Bool {
		guard let program = find()?.program, let identity = StoredFile.identity(ofFileAt: executable.path) else { return false }

		return program != identity
	}

	static func isPortInUse(_ port: Int32) -> Bool { wired_is_port_in_use(port) }
}
