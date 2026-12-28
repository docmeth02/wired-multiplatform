import Foundation

@testable import WiredCore

#if os(Windows)
let system = "Windows"
#else
let system = "Linux"
#endif

/// The passwords that the system keeps for bookmarks: WiredProbe passwords
func checkPasswords() async throws {
	let store = Keychain(service: "wired-probe")
	var bookmark = Bookmark(name: "Prüfung", address: ServerAddress(host: "localhost"), login: "alex")

	func check(_ what: String, _ expected: String) async throws {
		let password = try await store.password(for: bookmark)

		guard password == expected else { fatalError("\(what): “\(password)”") }

		print("ok   \(what)")
	}

	try await check("there is none at first", "")
	try await store.setPassword("Käse \"🐧\"", for: bookmark)
	try await check("it is saved", "Käse \"🐧\"")
	try await store.setPassword("second", for: bookmark)
	try await check("it is replaced", "second")
	bookmark.login = "mira"
	try await check("another login doesn't get it", "")
	try await store.setPassword("third", for: bookmark)
	try await check("the other login has its own", "third")
	bookmark.login = "alex"
	try await check("the first one is gone then", "")
	try await store.setPassword("", for: bookmark)
	try await store.setPassword("", for: bookmark)
	bookmark.login = "mira"
	try await check("it is removed", "")
}

/// Two users on a real server, through the model of Wired Client: WiredProbe <host:port>
@MainActor
func run() async throws {
	guard CommandLine.arguments.count > 1, let address = ServerAddress(CommandLine.arguments[1]) else {
		fatalError("usage: WiredProbe <host:port>")
	}

	let settings = Settings(defaults: UserDefaults(suiteName: "wired-probe")!)
	let certificates = CertificateStore(applicationID: "wired-probe")

	func logIn(_ nick: String, login: String) async throws -> Session {
		settings.profile = Profile(nick: nick, status: "on \(system)")

		let credentials = Credentials(login: login, password: login == Credentials.guest ? "" : "secret")
		let login = try await Login(to: address, with: credentials, as: settings.profile, certificates: certificates)

		return Session(login, address: address, credentials: credentials, settings: settings, certificates: certificates,
			alerts: AlertQueue(), reservedPaths: ReservedPaths())
	}

	func wait(_ what: String, until condition: () -> Bool) async throws {
		let deadline = ContinuousClock.now + .seconds(10)

		while !condition() {
			guard ContinuousClock.now < deadline else { fatalError("timeout: \(what)") }

			try await Task.sleep(for: .milliseconds(10))
		}

		print("ok   \(what)")
	}

	let alex = try await logIn("Alex", login: "admin")
	let mira = try await logIn("Mira", login: "guest")

	print("     \(alex.serverInfo.name), \(alex.security.protocolVersion), \(alex.security.cipher)")
	try await wait("both see each other") { alex.publicChat.people.map(\.nick) == ["Alex", "Mira"] }
	mira.submit("Grüße aus \(system) 🐧", in: mira.publicChat)
	try await wait("chat arrives") { alex.publicChat.transcript.entries.last?.plainText == "Mira: Grüße aus \(system) 🐧" }
	alex.submit("/topic Friday at 20:00", in: alex.publicChat)
	try await wait("topic arrives") { mira.publicChat.topic?.text == "Friday at 20:00" }
	alex.files.open(RemotePath.root)
	try await wait("folder is listed") { alex.files.listings[RemotePath.root]?.isLoading == false }
	mira.close()
	try await wait("leaving arrives") { alex.publicChat.people.count == 1 }
	alex.publicChat.transcript.entries.forEach { print("     | \($0.plainText)") }
	alex.close()
}

if CommandLine.arguments.dropFirst().first == "passwords" {
	try await checkPasswords()
} else {
	try await run()
}
