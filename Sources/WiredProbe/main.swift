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

/// How pictures of other users are read: WiredProbe pictures <tests/pictures>
func checkPictures(in folder: URL) async {
	func check(_ what: String, _ isRight: Bool) {
		guard isRight else { fatalError("wrong: \(what)") }

		print("ok   \(what)")
	}

	func icon(_ name: String) -> CGImage? {
		(try? Data(contentsOf: folder.appendingPathComponent(name))).flatMap(Icon.init)?.image
	}

	/// Whether a pixel is red or blue. JPEG doesn't keep colors exactly.
	func isRed(_ image: CGImage, _ x: Int, _ y: Int) -> Bool? {
		let pixel = [UInt8](image.pixels.dropFirst(y * image.bytesPerRow + x * 4).prefix(4))

		guard pixel.count == 4, pixel[3] == 255, pixel[1] < 40 else { return nil }

		return pixel[0] > 200 && pixel[2] < 40 ? true : pixel[2] > 200 && pixel[0] < 40 ? false : nil
	}

	for name in ["good.png", "good.gif", "good.bmp", "good.ico", "good.tiff", "good.jpg"] {
		let image = icon(name)

		check(name, image.map { $0.width == 40 && $0.height == 20 && isRed($0, 5, 10) == true && isRed($0, 34, 10) == false } ?? false)
	}

	check("a larger one gets smaller", icon("large.png").map { $0.width == 64 && $0.height == 32 && isRed($0, 5, 10) == true } ?? false)

	for name in ["wide.png", "webp.webp", "cut.png", "text.png", "huge.bmp", "missing"] {
		check("\(name) is refused", icon(name) == nil)
	}

	check("nothing is refused", Icon(Data()) == nil)

	for name in ["turned.jpg", "turned.tiff"] {
		let own = await Icon.data(from: folder.appendingPathComponent(name))
		let image = own.flatMap(Icon.init)?.image

		check("\(name) as an own picture is a PNG", own?.starts(with: [0x89, 0x50, 0x4E, 0x47]) == true)
		check("\(name) is turned as the camera was held", image.map { $0.width == 20 && $0.height == 40 && isRed($0, 10, 5) == true && isRed($0, 10, 34) == false } ?? false)
	}

	check("a wide file can be an own picture", await Icon.data(from: folder.appendingPathComponent("wide.png")) != nil)
	check("a text can't", await Icon.data(from: folder.appendingPathComponent("text.png")) == nil)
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
} else if CommandLine.arguments.dropFirst().first == "pictures" {
	await checkPictures(in: URL(fileURLWithPath: CommandLine.arguments.dropFirst(2).first ?? "tests/pictures"))
} else {
	try await run()
}
