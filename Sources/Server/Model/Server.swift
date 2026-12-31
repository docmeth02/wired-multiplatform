import Foundation

/// Controls the server, which a helper of each system runs. The methods that change its state wait for the result.
final class WCServer: Sendable {
	private static let startTimeout = 30.0
	private static let stopTimeout = 15.0
	private static let launchTimeout = 3.0
	private static let server = WCServer()

	static func shared() -> WCServer! { server }

	// MARK: - The program

	func executablePath() -> String! { ServerProcess.executable.path }

	private func output(_ arguments: [String]) -> (text: String, status: Int32)? {
		let process = Process(), pipe = Pipe()

		process.executableURL = ServerProcess.executable
		process.arguments = arguments
		process.standardInput = FileHandle.nullDevice
		process.standardOutput = pipe
		process.standardError = pipe

		guard (try? process.run()) != nil else { return nil }

		let data = pipe.fileHandleForReading.readDataToEndOfFile()

		process.waitUntilExit()

		return (String(decoding: data, as: UTF8.self).replacing("\r\n", with: "\n"), process.terminationStatus)
	}

	/// What the program prints, errors as well.
	func output(withArguments arguments: [String], status: UnsafeMutablePointer<Int32>?) -> String! {
		guard let output = output(arguments) else { return nil }

		status?.pointee = output.status

		return output.text
	}

	func problems(inLog log: String) -> String! { Self.problems(in: log) }

	func version() -> String? {
		output(["-v"])?.text.trimmingCharacters(in: .whitespacesAndNewlines)
	}

	func path(forSetting key: String, defaultPath path: String) -> String! {
		(try? WCConfig(contentsOfFile: WCExpandWiredPath("etc/wired.conf")))?.path(forKey: key) ?? WCExpandWiredPath(path)
	}

	// MARK: - State

	/// It has started once it listens for connections and transfers.
	func isRunning() -> Bool { (ServerProcess.find()?.port ?? 0) > 0 }

	/// The port the process listens on, which the configuration may not say any more.
	func port() -> Int32 { Int32(ServerProcess.find()?.port ?? 0) }

	func status() -> [Any]? {
		guard let data = try? StoredFile.read(path(forSetting: "status", defaultPath: "wired.status")) else { return nil }

		let fields = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: " ")

		return fields.count >= 9 ? fields : nil
	}

	func administratorNameWithoutPassword() -> String? {
		guard let users = try? WCAccounts(contentsOfFile: path(forSetting: "users", defaultPath: "users"), type: .user),
			let groups = try? WCAccounts(contentsOfFile: path(forSetting: "groups", defaultPath: "groups"), type: .group) else { return nil }

		return users.administratorWithoutPassword(inGroups: groups)?.name()
	}

	/// An update replaces the program while the process still runs the previous one.
	func needsRestartAfterUpdate() -> Bool { ServerProcess.isOutdated() }

	// MARK: - Starting

	private func checkPasswords() throws {
		if let name = administratorNameWithoutPassword() {
			throw serverError(String(localized: "The account \"\(name)\" needs a password"),
				String(localized: "It can administer the server, so anybody could take over the server without one. Set the password in the accounts."))
		}
	}

	func checkPort(_ port: Int32) throws {
		guard (1...65534).contains(port) else {
			throw serverError(String(localized: "The port number is not valid"), String(localized: "Enter a port between 1 and 65534 in the settings."))
		}
	}

	/// Of a server that somebody else has started.
	func checkUse(ofPort port: Int32) throws {
		if ServerProcess.isPortInUse(port) || ServerProcess.isPortInUse(port + 1) {
			throw serverError(String(format: String(localized: "Port %d or %d is already in use"), port, port + 1),
				String(localized: "Another program, perhaps another Wired Classic server, uses it. Quit that program or choose another port in the settings."))
		}
	}

	private func checkConfig() throws {
		let config = try WCConfig(contentsOfFile: WCExpandWiredPath("etc/wired.conf"))
		let port = config.int(forKey: "port")

		try checkPort(port)
		try checkUse(ofPort: port)

		let result = output(["-t", "-D", "-d", WCDataPath(), "-f", config.path()])

		if result?.status != 0 {
			throw serverError(String(localized: "The server cannot use its configuration"), Self.problems(in: result?.text ?? ""))
		}
	}

	/// "Dec 24 12:00:00 wired[123]: Error: Text"
	static func problems(in log: String) -> String {
		log.split(whereSeparator: \.isNewline).compactMap { line in
			["Warning", "Error", "Fatal"].lazy.compactMap { line.range(of: "]: \($0): ") }.first.map { String(line[$0.upperBound...]) }
		}.joined(separator: "\n")
	}

	private func logSize() -> UInt64 {
		(try? FileManager.default.attributesOfItem(atPath: WCSettings.shared().logFile())[.size] as? NSNumber)?.uint64Value ?? 0
	}

	private func log(from offset: UInt64) -> String {
		guard let file = FileHandle(forReadingAtPath: WCSettings.shared().logFile()) else { return "" }

		// The server may have shortened the file.
		try? file.seek(toOffset: logSize() < offset ? 0 : offset)

		return String(decoding: (try? file.readToEnd()) ?? Data(), as: UTF8.self)
	}

	func start() throws {
		if isRunning() { return }

		try checkPasswords()
		try checkConfig()

		let offset = logSize(), begin = Date()

		try ServerProcess.start(WCSettings.shared().launchArguments())

		while -begin.timeIntervalSinceNow < Self.startTimeout {
			if isRunning() { return }

			if log(from: offset).contains("]: Fatal: ") { break }

			if -begin.timeIntervalSinceNow > Self.launchTimeout, ServerProcess.find() == nil { break }

			Thread.sleep(forTimeInterval: 0.2)
		}

		let problems = Self.problems(in: log(from: offset))

		throw serverError(String(localized: "The server could not be started"), problems.isEmpty ? ServerProcess.lastResult() : problems)
	}

	// MARK: - Commands

	private func send(_ command: ServerProcess.Command) throws {
		do {
			try ServerProcess.send(command)
		} catch {
			throw serverError(String(localized: "The server does not respond"),
				ServerProcess.find() == nil ? String(localized: "Wired Classic is not running") : error.localizedDescription)
		}
	}

	func stop() throws {
		try send(.stop)

		let begin = Date()

		while ServerProcess.find() != nil {
			guard -begin.timeIntervalSinceNow < Self.stopTimeout else {
				throw serverError(String(localized: "The server could not be stopped"), String(localized: "It is still running. Try again in a moment."))
			}

			Thread.sleep(forTimeInterval: 0.1)
		}
	}

	func restart() throws {
		if isRunning() {
			try stop()
		}

		try start()
	}

	func reload() throws { try send(.reload) }
	func registerWithTrackers() throws { try send(.register) }
	func indexFiles() throws { try send(.index) }

	// MARK: - Login

	func startsAtLogin() -> Bool { LoginItem.isOn }

	func setStartsAtLogin(_ value: Bool) throws {
		// Nobody could enter a password when the server starts by itself.
		if value {
			try checkPasswords()
		}

		try LoginItem.set(value)
	}

	/// The application was moved, or a setting that is passed to the server has changed.
	func updateLaunchAgent() throws {
		if LoginItem.isOutdated {
			try LoginItem.set(true)
		}
	}
}
