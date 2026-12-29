import Foundation
import Synchronization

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

/// Where files from a server may go: WiredProbe paths
func checkPaths() throws {
	func check(_ what: String, _ isRight: Bool) {
		guard isRight else { fatalError("wrong: \(what)") }

		print("ok   \(what)")
	}

	let manager = FileManager.default
	let folder = try manager.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: manager.temporaryDirectory, create: true).resolvingLinks()
	let downloads = folder.appending(path: "downloads"), outside = folder.appending(path: "outside")

	defer { try? manager.removeItem(at: folder) }

	try manager.createDirectory(at: downloads, withIntermediateDirectories: true)
	try manager.createDirectory(at: outside, withIntermediateDirectories: true)

	/// Everything that is there, with the names of folders in front.
	func names(in folder: URL) -> Set<String> {
		Set((manager.enumerator(atPath: folder.path)?.allObjects as? [String] ?? []).map { $0.replacingOccurrences(of: "\\", with: system == "Windows" ? "/" : "\\") })
	}

	func plan(_ paths: [String]) throws -> DownloadPlan {
		try DownloadPlan(try paths.map { path in
			try RemoteFile(Fields([path.hasSuffix("/") ? String(path.dropLast()) : path, path.hasSuffix("/") ? "1" : "0", "1", "", ""].joined(separator: "\u{1C}")))
		}, of: "/shared", into: downloads)
	}

	func save(_ item: TransferItem, _ text: String) throws -> URL {
		let location = try DownloadLocation(item.url.lastPathComponent, in: item.url.deletingLastPathComponent())

		try location.open(at: 0).write(Data(text.utf8))

		return try location.complete()
	}

	let hostile = try plan(["/shared/../up.txt", "/elsewhere/a.txt", "/shared/..", "/shared/./dot.txt", "/shared/..\\..\\outside\\back.txt",
		"/shared/readme.txt:stream", "/shared/NUL", "/shared/con.txt", "/shared/end. .", "/shared/C:\\Windows\\x.txt", "/shared/what?*.txt"])

	for item in hostile.items {
		_ = try save(item, item.remotePath)
	}

	check("nothing gets out of the folder", names(in: outside).isEmpty && names(in: folder).allSatisfy { $0.hasPrefix("downloads") || $0 == "outside" })
	check("names with dots are left out", hostile.skippedCount == 4)
	check("every other file is there", names(in: downloads).count == 7 && !names(in: downloads).contains { $0.contains("/") })

	for item in hostile.items {
		guard let data = try? Data(contentsOf: item.url), data == Data(item.remotePath.utf8) else { fatalError("wrong content: \(item.url.path)") }
	}

	check("every file has its content", true)

	if system == "Windows" {
		check("names are changed for Windows", names(in: downloads) == [".._.._outside_back.txt", "readme.txt_stream", "NUL_", "con_.txt", "end___",
			"C__Windows_x.txt", "what__.txt"])
		check("a file has the mark of the web", (try? Data(contentsOf: URL(filePath: hostile.items[0].url.path + ":Zone.Identifier")))?.isEmpty == false)
	}

	let two = try plan(["/shared/twice.txt"]).items[0]

	check("a name that is taken gets a number", try save(two, "1").lastPathComponent == "twice.txt" && save(two, "2").lastPathComponent == "twice 2.txt")

	let deep = "/shared/" + (1...12).map { "folder \($0) with a long name" }.joined(separator: "/") + "/file.txt"

	check("a long path works", try save(plan([deep]).items[0], "deep").path.count > 300)

	do {
		try manager.createSymbolicLink(at: downloads.appending(path: "link"), withDestinationURL: outside)
	} catch {
		// Windows only allows it to developers and administrators.
		return print("     no links: \(error.localizedDescription)")
	}

	check("a link is not followed", try plan(["/shared/link/a.txt"]).items.isEmpty)

	func opens(_ path: String) -> Bool {
		(try? LocalFile(writing: downloads.appending(path: path), from: 0)) != nil
	}

	try manager.createSymbolicLink(at: downloads.appending(path: "linked.txt"), withDestinationURL: outside.appending(path: "new.txt"))
	check("no file is opened behind a link", !opens("link/a.txt") && !opens("linked.txt") && opens("own.txt"))
	check("nothing is behind the links", names(in: outside).isEmpty)

	// Somebody else puts a link in the place of a folder while files are opened in it.
	let place = downloads.appending(path: "swapped"), aside = downloads.appending(path: "aside")
	let isDone = Mutex(false)
	let swapping = Thread {
		while !isDone.withLock(\.self) {
			guard (try? FileManager.default.moveItem(at: place, to: aside)) != nil else { continue }

			try? FileManager.default.createSymbolicLink(at: place, withDestinationURL: outside)
			Thread.sleep(forTimeInterval: 0.0002)
			try? FileManager.default.removeItem(at: place)

			while (try? FileManager.default.moveItem(at: aside, to: place)) == nil {}
			Thread.sleep(forTimeInterval: 0.001)
		}
	}

	try manager.createDirectory(at: place, withIntermediateDirectories: true)
	swapping.start()

	let deadline = ContinuousClock.now + .seconds(5)
	var opened = 0, refused = 0

	while ContinuousClock.now < deadline {
		if opens("swapped/file.txt") { opened += 1 } else { refused += 1 }
	}

	isDone.withLock { $0 = true }
	check("a link that comes in between is not followed either (\(opened) opened, \(refused) refused)", opened > 0 && refused > 0 && names(in: outside).isEmpty)
}

/// Two transfers must never use the same file.
@MainActor
func checkReservedPaths() throws {
	func transfer() throws -> Transfer {
		Transfer(download: try RemoteFile(Fields(["/shared/a.txt", "0", "1", "", ""].joined(separator: "\u{1C}"))))
	}

	let paths = ReservedPaths(), folder = FileManager.default.temporaryDirectory
	let first = try transfer(), second = try transfer(), third = try transfer()

	guard paths.reserve(folder.appending(path: "a.txt"), for: first), !paths.reserve(folder.appending(path: "a.txt"), for: second),
		!paths.reserve(folder.appending(path: "A.TXT"), for: second), !paths.reserve(folder, for: second),
		paths.reserve(folder.appending(path: "below"), for: second), !paths.reserve(folder.appending(path: "below/b.txt"), for: third) else {
		fatalError("a path was reserved twice")
	}

	paths.release(first)

	guard paths.reserve(folder.appending(path: "a.txt"), for: third) else { fatalError("a path stays reserved") }

	print("ok   no path is reserved twice")
}

/// The system may take names for the same that are different for Swift.
func checkPartialNames() throws {
	let manager = FileManager.default
	let folder = try manager.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: manager.temporaryDirectory, create: true)

	defer { try? manager.removeItem(at: folder) }

	for name in ["x.WiredTransfer", "x.wiredtransfer", "x.W\u{131}redTransfer", "x.W\u{130}redTransfer", "x.WiredTran\u{17F}fer", "x.\u{FF37}iredTransfer"] {
		let partial = folder.appending(path: "x.WiredTransfer")

		try Data("part".utf8).write(to: partial)

		let isSame = (try? Data(contentsOf: folder.appending(path: name))) == Data("part".utf8)

		guard !isSame || DownloadLocation.isPartialName(name) else { fatalError("\(name) is a partial file for the system") }
	}

	print("ok   no other name is that of a partial file")
}

/// Why no connection comes about: a port where nothing listens, a name that doesn't exist, and a server without TLS.
func checkErrors() async {
	for address in ["127.0.0.1:1", "nobody.invalid:2000", CommandLine.arguments.dropFirst(2).first ?? "127.0.0.1:2"] {
		do throws(LinkError) {
			_ = try Socket().connect(to: ServerAddress(address)!)
			print("     \(address): connected")
		} catch {
			print("     \(address): \(error.errorDescription ?? "") – \(error.failureReason ?? "")")
		}
	}
}

func checkLimit() {
	func limit(_ new: String, after old: String, _ expected: String) {
		guard new.limited(to: 5, after: old) == expected else { fatalError("\(old) to \(new): \(new.limited(to: 5, after: old))") }
	}

	limit("abc", after: "ab", "abc")
	limit("xabcde", after: "abcde", "abcde")
	limit("abXYZc", after: "abc", "abXYc")
	limit("abcdefg", after: "", "abcde")
	limit("aaaaaa", after: "aaaaa", "aaaaa")
	limit("1234", after: "123456789", "1234")
	limit("12345678", after: "123456789", "12345")
	limit("a👨‍👩‍👧👨‍👩‍👧bcd", after: "a👨‍👩‍👧bcd", "a👨‍👩‍👧bcd")
	print("ok   a text that gets too long keeps what was there")
}

/// Two users on a real server, through the model of Wired Client: WiredProbe <host:port>
/// Shows the servers that announce themselves on the local network, and where they are. `dns-sd -R` announces one without a server.
@MainActor
func checkNetwork() async throws {
	let browser = BonjourBrowser()
	let search = Task { @MainActor in
		var found: [LocalServer] = []

		for await servers in browser.servers() {
			found = servers
			print("     \(servers.count) found")
		}

		return found
	}

	try await Task.sleep(for: .seconds(6))
	search.cancel()

	for server in await search.value {
		let start = ContinuousClock.now
		let address = try await browser.address(of: server)

		print("     \(server.name): \(address), after \(ContinuousClock.now - start)")
	}

	do {
		_ = try await browser.address(of: LocalServer(name: "nobody", domain: "local"))
		fatalError("a server that isn't there was found")
	} catch let error as LinkError {
		print("ok   a server that isn't there: \(error)")
	}
}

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

	let alex = try await logIn("Alex", login: "admin")
	let mira = try await logIn("Mira", login: "guest")

	func wait(_ what: String, until condition: () -> Bool) async throws {
		let deadline = ContinuousClock.now + .seconds(10)

		while !condition() {
			guard ContinuousClock.now < deadline else {
				let transfers = alex.transfers.transfers.map { "\($0.name): \($0.state), \($0.failure ?? "no error")" }

				fatalError("timeout: \(what)\n\(transfers.joined(separator: "\n"))")
			}

			try await Task.sleep(for: .milliseconds(10))
		}

		print("ok   \(what)")
	}

	print("     \(alex.serverInfo.name), \(alex.security.protocolVersion), \(alex.security.cipher)")
	try await wait("both see each other") { alex.publicChat.people.map(\.nick) == ["Alex", "Mira"] }
	mira.submit("Grüße aus \(system) 🐧", in: mira.publicChat)
	try await wait("chat arrives") { alex.publicChat.transcript.entries.last?.plainText == "Mira: Grüße aus \(system) 🐧" }
	alex.submit("/topic Friday at 20:00", in: alex.publicChat)
	try await wait("topic arrives") { mira.publicChat.topic?.text == "Friday at 20:00" }
	alex.files.open(RemotePath.root)
	try await wait("folder is listed") { alex.files.listings[RemotePath.root]?.isLoading == false }

	let folder = FileManager.default.temporaryDirectory.appending(path: "wired-probe-\(UUID().uuidString)")
	let content = Data((0..<3_000_000).map { UInt8(truncatingIfNeeded: $0 / 7) })

	try FileManager.default.createDirectory(at: folder.appending(path: "sent/below"), withIntermediateDirectories: true)
	try content.write(to: folder.appending(path: "sent/below/Käse.bin"))
	try Data("text".utf8).write(to: folder.appending(path: "sent/a.txt"))

	defer { try? FileManager.default.removeItem(at: folder) }

	settings.downloadFolder = folder.appending(path: "received", directoryHint: .isDirectory)
	try FileManager.default.createDirectory(at: settings.downloadFolder, withIntermediateDirectories: true)
	alex.transfers.upload(folder.appending(path: "sent"), to: RemotePath.root)
	try await wait("folder is uploaded") { alex.transfers.transfers.last?.state == .finished }
	alex.files.reload()
	try await wait("it is in the list") { alex.files.listings[RemotePath.root]?.files.contains { $0.path == "/sent" } == true }
	alex.transfers.download(alex.files.listings[RemotePath.root]!.files.first { $0.path == "/sent" }!)
	try await wait("folder is downloaded") { alex.transfers.transfers.allSatisfy { $0.state == .finished } }

	guard let received = try? Data(contentsOf: folder.appending(path: "received/sent/below/Käse.bin")), received == content else { fatalError("the file is another one") }

	print("ok   the file is the same")
	mira.close()
	try await wait("leaving arrives") { alex.publicChat.people.count == 1 }
	alex.publicChat.transcript.entries.forEach { print("     | \($0.plainText)") }
	alex.close()
}

if CommandLine.arguments.dropFirst().first == "passwords" {
	try await checkPasswords()
} else if CommandLine.arguments.dropFirst().first == "network" {
	try await checkNetwork()
} else if CommandLine.arguments.dropFirst().first == "paths" {
	checkLimit()
	try checkReservedPaths()
	try checkPartialNames()
	try checkPaths()
} else if CommandLine.arguments.dropFirst().first == "errors" {
	await checkErrors()
} else if CommandLine.arguments.dropFirst().first == "pictures" {
	await checkPictures(in: URL(fileURLWithPath: CommandLine.arguments.dropFirst(2).first ?? "tests/pictures"))
} else {
	try await run()
}
