// swift-tools-version:6.2

import Foundation
import PackageDescription

// The sources of the Mac client come from the submodule in wired/ and are not changed here.
// WIRED_BUILD is a build folder of CMake with libwired in it, and TEPUI the folder of a checkout of TepUI. Core and views are one
// module, as on the Mac, and what starts them is another one. With WIRED_CORE, there is only the core, as a library without a window.
let environment = ProcessInfo.processInfo.environment
let build = environment["WIRED_BUILD"] ?? Context.packageDirectory + "/build"
let tepUI = environment["TEPUI"] ?? "../TepUI"
let onlyCore = environment["WIRED_CORE"] != nil
/// Which application: "client", or "server" for the one that runs a server.
let isServer = environment["WIRED_PROGRAM"] == "server"

let shared = ["Files", "Link", "Model", "Protocol"].map { "wired/WiredMac/\($0)" }

/// Files that only wrap a service of macOS. Those that are needed have a counterpart in Sources/Portable, or in the folder of the system.
let macOnly = [
	"Files/PictureLinkLoading.swift", "Link/CertificateStore.swift", "Link/ServiceBrowser.swift", "Link/Socket.swift",
	"Model/Announcer.swift", "Model/AppLanguage.swift", "Model/BannerImage.swift", "Model/FileActions.swift", "Model/LinkHandler.swift",
	"Model/OldClient.swift", "Model/OldSettings.swift", "Model/OtherCopies.swift", "Model/PasswordStore.swift",
].map { "wired/WiredMac/\($0)" }

let views = [
	"AccountParts", "AccountsView", "ApplicationsView", "BlockLook", "BoardSheets", "BoardTopicView", "BoardsView", "BookmarkSettings", "BookmarkView",
	"ChatSettings", "ChatView", "ConnectsView", "CountBadge", "Descriptions", "EmojiSuggestions", "EventDescriptions", "EventLogView", "FileInspector",
	"FilesView", "FormatCommands", "ImportView", "InvitationCodesView", "LabeledField", "LinkOpening", "LinkedText", "ListSelection", "LoadingView",
	"MainView", "MemberProfileView", "MessagesView", "MonitorView", "NewFilesView", "NewsView", "OutdatedNote", "PagesView", "PasswordField",
	"PeopleView", "PictureActions", "PictureComposer", "PictureView", "PictureViewer", "ReactionViews", "RegistrationView", "ReplyBar", "RightsView",
	"SearchView", "ServerInfoView", "ServerSettingsView", "SessionView", "SettingsControls", "SheetFrame", "Sheets", "SidebarView", "SplitPage",
	"StartView", "SystemEventPresenter", "TextShade", "TrackerView", "TransfersView", "UserInfoView",
].map { "wired/WiredMac/Views/\($0).swift" }

/// A target in the root folder would take all resources below it, also those of the Mac apps.
func others(in folder: String, than used: [String]) -> [String] {
	let names = (try? FileManager.default.contentsOfDirectory(atPath: Context.packageDirectory + "/" + folder)) ?? []

	return names.filter { !used.contains($0) }.map { folder + "/" + $0 }.sorted()
}

func exists(_ path: String) -> Bool {
	FileManager.default.fileExists(atPath: Context.packageDirectory + "/" + path)
}

let unused = others(in: "wired", than: ["WiredMac"])
	+ others(in: "wired/WiredMac", than: ["Files", "Link", "Model", "Protocol", "Views", "Localizable.xcstrings"]) + ["Sources/Server/Texts"]

#if os(Windows)
let system = "Sources/Windows"
let systemOnly = ["Sources/Linux", "wired/WiredMac/Model/ShellCommand.swift", "wired/WiredMac/Files/DownloadLocation.swift",
	"wired/WiredMac/Model/ReservedPaths.swift"]
let headers: [SwiftSetting] = [.unsafeFlags(["-Xcc", "-I\(Context.packageDirectory)/wired/libwired/windows"])]
// Everything else is in the DLL.
let libraryNames = ["wired", "advapi32", "ole32", "shell32", "windowscodecs"]
let services: [Target] = [
	.systemLibrary(name: "CPictures", path: "Sources/CPictures"),
	.systemLibrary(name: "CFileManager", path: "Sources/CFileManager"),
]
let dialogs = Target.target(name: "CDialogs", path: "Sources/CDialogs/windows")
let passwords = Target.systemLibrary(name: "CPasswords", path: "Sources/CPasswords")
#else
let system = "Sources/Linux"
let systemOnly = ["Sources/Windows"]
let headers: [SwiftSetting] = [.unsafeFlags(["-I\(build)/libwired/include", "-I\(Context.packageDirectory)/wired/libwired", "-DWI_SSL", "-DWI_PTHREADS",
	"-DWI_RSA", "-DWI_DIGESTS", "-DWI_CIPHERS"].flatMap { ["-Xcc", $0] })]
let libraryNames = ["wired", "ssl", "crypto", "xml2", "sqlite3", "z", "unistring", "tinfo"]
let services: [Target] = [
	.systemLibrary(name: "CPictures", path: "Sources/CPictures", pkgConfig: "gdk-pixbuf-2.0", providers: [.apt(["libgdk-pixbuf-2.0-dev"])]),
	.systemLibrary(name: "CFileManager", path: "Sources/CFileManager", pkgConfig: "gio-2.0", providers: [.apt(["libglib2.0-dev"])]),
]
let dialogs = Target.systemLibrary(name: "CDialogs", path: "Sources/CDialogs", pkgConfig: "libadwaita-1", providers: [.apt(["libadwaita-1-dev"])])
let passwords = Target.systemLibrary(name: "CPasswords", path: "Sources/CPasswords", pkgConfig: "libsecret-1", providers: [.apt(["libsecret-1-dev"])])
#endif

/// Off Apple's systems Foundation doesn't bring these along.
let observation: [SwiftSetting] = [.unsafeFlags(["Observation", "FoundationNetworking"].flatMap { ["-import-module", $0] }.flatMap { ["-Xfrontend", $0] })]
let libraries: [LinkerSetting] = [.unsafeFlags(["-L\(build)/libwired"])]
	+ libraryNames.map { .linkedLibrary($0) }

var products: [Product] = []
let dependencies: [Package.Dependency] = [.package(name: "TepUI", path: tepUI), .package(url: "https://github.com/apple/swift-crypto.git", from: "4.0.0")]

func fromTepUI(_ names: [String]) -> [Target.Dependency] {
	names.map { .product(name: $0, package: "TepUI") }
}

/// Parts of TepUI that have no views.
let small = fromTepUI(["os", "CoreGraphics", "UniformTypeIdentifiers"])

// These have the names of Apple's modules, so that the shared sources need no #if.
var targets: [Target] = [
	.target(name: "AppKit", path: "Sources/Modules/AppKit"),
	.target(name: "ImageIO", dependencies: ["CPictures"] + fromTepUI(["CoreGraphics"]), path: "Sources/Modules/ImageIO"),
	.target(name: "Network", path: "Sources/Modules/Network"),
	.target(name: "CryptoKit", dependencies: [.product(name: "Crypto", package: "swift-crypto")], path: "Sources/Modules/CryptoKit"),
	.systemLibrary(name: "CWired", path: "Sources/CWired"),
] + services

#if os(Windows)
let backend = "TepWinUI"
#else
let backend = "TepGTK"
#endif

let own: [Target.Dependency] = ["AppKit", "CryptoKit", "CWired", "CPictures", "CFileManager", "ImageIO", "Network"]

/// Most of the model is internal, and others need more of it: the module that starts the window, and packages that build on this one.
let openModule: [SwiftSetting] = [.unsafeFlags(["-enable-testing"])]

if onlyCore {
	products.append(.library(name: "WiredCore", targets: ["WiredCore"]))
	targets.append(.target(name: "WiredCore", dependencies: own + small, path: ".",
		exclude: macOnly + unused + systemOnly + ["wired/WiredMac/Localizable.xcstrings", "Sources/Texts"],
		sources: shared + ["wired/WiredMac/Views/Descriptions.swift", "Sources/Portable", system], swiftSettings: headers + observation + openModule,
		linkerSettings: libraries))
} else {
	let modules = own + ["CDialogs", "CPasswords"] + small + fromTepUI(["TepUI", backend, "SwiftUI", "CoreTransferable", "UserNotifications"])
	// TepUI has the localization itself.
	let withoutLocalization = macOnly + unused + systemOnly + ["Sources/Portable/Localization.swift"]
	let texts = ["wired/WiredMac/Localizable.xcstrings", "Sources/Texts"]
	let sources = shared + views + ["Sources/Portable", system, "Sources/Window"]
	let settings = headers + observation + [.define("WIRED_WINDOW"), .unsafeFlags(["-parse-as-library"])]

	targets += [
		dialogs,
		passwords,
		.target(name: "WiredCore", dependencies: modules, path: ".", exclude: withoutLocalization + texts, sources: sources,
			swiftSettings: settings + openModule, linkerSettings: libraries),
	]

	let start = ["WiredCore"] + modules

	#if os(Windows)
	// The launcher of TepUI has the window and loads this as a DLL. The catalogue of texts belongs next to it.
	products.append(.library(name: "WiredWindow", type: .dynamic, targets: ["WiredWindow"]))
	targets.append(.target(name: "WiredWindow", dependencies: start, path: "Sources/Start", swiftSettings: settings))
	#else
	targets.append(.executableTarget(name: "WiredWindow", dependencies: start, path: ".",
		exclude: withoutLocalization, sources: ["Sources/Start"], resources: [.copy("wired/WiredMac/Localizable.xcstrings")] + ["de", "en", "fr", "it", "ja"].map { .copy("Sources/Texts/\($0).lproj") },
		swiftSettings: settings))
	#endif
}

// The tests are not part of the repository.
if exists("Sources/WiredProbe") {
	targets.append(.executableTarget(name: "WiredProbe", dependencies: ["WiredCore"], swiftSettings: headers + (onlyCore ? [] : [.define("WIRED_WINDOW")])))
}

if isServer {
	// The model of the Mac app with counterparts of its classes in Objective-C, and its tests.
	let models = ["AccountsModel", "Backup", "BackupAccounts", "BackupReader", "BackupSettings", "ConfigModel", "FileError", "FileExchange", "Prompter", "RestorePlan",
		"ServerBackup", "ServerDatabase", "ServerFiles", "ServerModel", "ServerModel+Backup", "ServerReset", "ServerRestore", "SharedFiles", "SharedFolders", "StatusModel"].map { "wired/WiredServer/Model/\($0).swift" }
	let portable = ["Sources/Portable/Formats.swift", "Sources/Portable/PictureFormats.swift", "Sources/Portable/Localization.swift", "wired/WiredMac/Files/ImageCoding.swift",
		"wired/WiredMac/Link/BlockingWork.swift", "wired/WiredMac/Model/ArrayByID.swift", "wired/WiredMac/Model/Icon.swift", "Sources/Portable/AppLanguage.swift", system + "/Environment.swift"]
	#if os(Windows)
	let folder = "Sources/Server/Windows"
	let linked: [LinkerSetting] = [.unsafeFlags(["-L\(build)/libwired"])]
		+ ["wired", "advapi32", "gdi32", "iphlpapi", "ole32", "shell32", "user32", "windowscodecs", "winsqlite3", "ws2_32"].map { .linkedLibrary($0) }
	#else
	let folder = "Sources/Server/Linux"
	let linked: [LinkerSetting] = [.linkedLibrary("sqlite3")]
	#endif

	products = []
	targets = [
		.target(name: "AppKit", path: "Sources/Modules/AppKit"),
		.target(name: "ImageIO", dependencies: ["CPictures"] + fromTepUI(["CoreGraphics"]), path: "Sources/Modules/ImageIO"),
		.target(name: "WiredServerModel", path: "Sources/Modules/WiredServerModel"),
		.target(name: "WiredFoundation", path: "Sources/Modules/WiredFoundation"),
		.target(name: "CryptoKit", dependencies: [.product(name: "Crypto", package: "swift-crypto")], path: "Sources/Modules/CryptoKit"),
		.systemLibrary(name: "CServer", path: "Sources/CServer"),
		.systemLibrary(name: "SQLite3", path: "Sources/CSQLite"),
		.target(name: "CRights", path: "Sources/CRights"),
		services[1], services[2],
		.target(name: "WiredServerKit", dependencies: ["AppKit", "CryptoKit", "ImageIO", "WiredServerModel", "WiredFoundation", "CRights", "CServer", "SQLite3", "CPictures",
			.product(name: "CryptoExtras", package: "swift-crypto")] + small, path: ".",
			exclude: others(in: "wired", than: ["WiredMac", "WiredServer"]) + others(in: "wired/WiredMac", than: ["Files", "Link", "Model"])
				+ others(in: "wired/WiredServer", than: ["Model", "Views"]) + ["Sources/Texts", "Sources/Server/Texts"],
			sources: models + portable + ["Sources/Server/Core.swift", "Sources/Server/Model", folder], swiftSettings: observation, linkerSettings: linked),
	]

	if exists("tests/WiredServerTests") {
		targets.append(.testTarget(name: "WiredServerTests", dependencies: ["WiredServerKit", "WiredServerModel", "CServer", "CryptoKit",
			.product(name: "CryptoExtras", package: "swift-crypto")], path: "tests/WiredServerTests"))
	}

	if !onlyCore {
		let pages = ["AccountsView", "AdvancedPage", "GeneralPage", "MainView", "OverviewView", "ResetSection", "RightsView"].map { "wired/WiredServer/Views/\($0).swift" }
			+ ["AccountParts", "LabeledField", "SettingsControls"].map { "wired/WiredMac/Views/\($0).swift" }
		let modules: [Target.Dependency] = ["AppKit", "CryptoKit", "ImageIO", "WiredServerModel", "WiredFoundation", "CRights", "CServer", "SQLite3", "CPictures", "CFileManager", "CDialogs",
			.product(name: "CryptoExtras", package: "swift-crypto")] + small + fromTepUI(["TepUI", backend, "SwiftUI", "Charts", "CoreTransferable"])
		let left = others(in: "wired", than: ["WiredMac", "WiredServer"]) + others(in: "wired/WiredMac", than: ["Files", "Link", "Model", "Views"])
			+ others(in: "wired/WiredServer", than: ["Model", "Views", "Localizable.xcstrings"]) + ["Sources/Texts", "Sources/Portable/Localization.swift"]
		let sources = models + portable.filter { !$0.hasSuffix("Localization.swift") } + pages
			+ ["Sources/Window/AvatarView.swift", "Sources/Window/LanguageSection.swift", "Sources/Window/ShowInFileManager.swift", "Sources/Server/Model", "Sources/Server/Window", folder]
		let settings = observation + [.define("WIRED_WINDOW"), .unsafeFlags(["-parse-as-library"])]

		// Core and views are one module here too, in place of those for the tests.
		targets.removeAll { ["WiredServerKit", "WiredServerTests"].contains($0.name) }

		#if os(Windows)
		products.append(.library(name: "WiredServerWindow", type: .dynamic, targets: ["WiredServerWindow"]))
		targets += [
			dialogs,
			.target(name: "WiredServerWindow", dependencies: modules, path: ".",
				exclude: left + ["wired/WiredServer/Localizable.xcstrings", "Sources/Server/Texts"],
				sources: sources + ["Sources/Windows/ErrorLog.swift"], swiftSettings: settings, linkerSettings: linked),
		]
		#else
		targets += [
			dialogs,
			.executableTarget(name: "WiredServerWindow", dependencies: modules, path: ".", exclude: left, sources: sources,
				resources: [.copy("wired/WiredServer/Localizable.xcstrings"), .copy("packages/com.zanka.WiredClassicServer.png")]
					+ ["de", "en", "fr", "it", "ja"].map { .copy("Sources/Server/Texts/\($0).lproj") },
				swiftSettings: settings, linkerSettings: linked),
		]
		#endif
	}
}

let package = Package(name: "WiredMultiplatform", defaultLocalization: isServer ? "en" : nil, products: products, dependencies: dependencies, targets: targets)
