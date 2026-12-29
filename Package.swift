// swift-tools-version:6.2

import Foundation
import PackageDescription

// The sources of the Mac client come from the submodule in wired/ and are not changed here.
// WIRED_BUILD is a build folder of CMake with libwired in it. With TEPUI, the folder of a checkout of TepUI, the window is
// built instead of the core: there, core and views are one module, as on the Mac.
let environment = ProcessInfo.processInfo.environment
let build = environment["WIRED_BUILD"] ?? "build"
let tepUI = environment["TEPUI"]
/// Which application: "client", or "server" for the one that runs a server.
let isServer = environment["WIRED_PROGRAM"] == "server"

let shared = ["Files", "Link", "Model", "Protocol"].map { "wired/WiredMac/\($0)" }

/// Files that only wrap a service of macOS. Those that are needed have a counterpart in Sources/Portable, or in the folder of the system.
let macOnly = [
	"Link/CertificateStore.swift", "Link/ServiceBrowser.swift", "Link/Socket.swift",
	"Model/Announcer.swift", "Model/FileActions.swift", "Model/Icon.swift", "Model/LinkHandler.swift",
	"Model/OldClient.swift", "Model/OldSettings.swift", "Model/OtherCopies.swift", "Model/PasswordStore.swift",
].map { "wired/WiredMac/\($0)" }

let views = [
	"AccountParts", "AccountsView", "BookmarkSettings", "BookmarkView", "ChatSettings", "CountBadge", "Descriptions", "FileInspector", "FilesView",
	"ImportView", "LabeledField", "LinkedText", "ListSelection", "LoadingView", "MainView", "MessagesView", "NewsView",
	"PasswordField", "PeopleView", "SearchView", "ServerInfoView", "SettingsControls", "SessionView", "SheetFrame",
	"Sheets", "SidebarView", "SplitPage", "StartView", "SystemEventPresenter", "TrackerView", "TransfersView", "UserInfoView",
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
let headers: [SwiftSetting] = [.unsafeFlags(["-Xcc", "-Iwired/libwired/windows"])]
// Everything else is in the DLL.
let libraryNames = ["wired", "advapi32", "ole32", "shell32", "windowscodecs"]
let services: [Target] = [
	.systemLibrary(name: "CPasswords", path: "Sources/CPasswords"),
	.systemLibrary(name: "CPictures", path: "Sources/CPictures"),
	.systemLibrary(name: "CFileManager", path: "Sources/CFileManager"),
]
#else
let system = "Sources/Linux"
let systemOnly = ["Sources/Windows"]
let headers: [SwiftSetting] = [.unsafeFlags(["-I\(build)/libwired/include", "-Iwired/libwired", "-DWI_SSL", "-DWI_PTHREADS",
	"-DWI_RSA", "-DWI_DIGESTS", "-DWI_CIPHERS"].flatMap { ["-Xcc", $0] })]
let libraryNames = ["wired", "ssl", "crypto", "xml2", "sqlite3", "z", "unistring", "tinfo"]
let services: [Target] = [
	.systemLibrary(name: "CPasswords", path: "Sources/CPasswords", pkgConfig: "libsecret-1", providers: [.apt(["libsecret-1-dev"])]),
	.systemLibrary(name: "CPictures", path: "Sources/CPictures", pkgConfig: "gdk-pixbuf-2.0", providers: [.apt(["libgdk-pixbuf-2.0-dev"])]),
	.systemLibrary(name: "CFileManager", path: "Sources/CFileManager", pkgConfig: "gio-2.0", providers: [.apt(["libglib2.0-dev"])]),
]
#endif

/// Off Apple's systems Foundation doesn't bring Observation along.
let observation: [SwiftSetting] = [.unsafeFlags(["-import-module", "Observation"].flatMap { ["-Xfrontend", $0] })]
let libraries: [LinkerSetting] = [.unsafeFlags(["-L\(build)/libwired"])]
	+ libraryNames.map { .linkedLibrary($0) }

var products: [Product] = []
var dependencies: [Package.Dependency] = [.package(url: "https://github.com/apple/swift-crypto.git", from: "4.0.0")]

// These have the names of Apple's modules, so that the shared sources need no #if.
var targets: [Target] = [
	.target(name: "AppKit", path: "Sources/Modules/AppKit"),
	.target(name: "CryptoKit", dependencies: [.product(name: "Crypto", package: "swift-crypto")], path: "Sources/Modules/CryptoKit"),
	.systemLibrary(name: "CWired", path: "Sources/CWired"),
] + services

#if os(Windows)
let backend = "TepWinUI"
#else
let backend = "TepGTK"
#endif

if let tepUI {
	dependencies.append(.package(name: "TepUI", path: tepUI))

	let modules: [Target.Dependency] = ["AppKit", "CryptoKit", "CWired", "CPasswords", "CPictures", "CFileManager"]
		+ ["TepUI", backend, "SwiftUI", "os", "CoreGraphics", "CoreTransferable", "UniformTypeIdentifiers", "UserNotifications"].map { .product(name: $0, package: "TepUI") }
	// TepUI has the localization itself.
	let withoutLocalization = macOnly + unused + systemOnly + ["Sources/Portable/Localization.swift"]
	let sources = shared + views + ["Sources/Portable", system, "Sources/Window"]
	let settings = headers + observation + [.define("WIRED_WINDOW"), .unsafeFlags(["-parse-as-library"])]

	#if os(Windows)
	// The launcher of TepUI has the window and loads this as a DLL. The catalogue of texts belongs next to it.
	products.append(.library(name: "WiredWindow", type: .dynamic, targets: ["WiredWindow"]))
	targets.append(.target(name: "WiredWindow", dependencies: modules, path: ".",
		exclude: withoutLocalization + ["wired/WiredMac/Localizable.xcstrings", "Sources/Texts"], sources: sources,
		swiftSettings: settings, linkerSettings: libraries))
	#else
	targets.append(.executableTarget(name: "WiredWindow", dependencies: modules, path: ".",
		exclude: withoutLocalization, sources: sources, resources: [.copy("wired/WiredMac/Localizable.xcstrings")] + ["de", "en", "fr", "it", "ja"].map { .copy("Sources/Texts/\($0).lproj") },
		swiftSettings: settings, linkerSettings: libraries))
	#endif
} else {
	targets += [
		.target(name: "os", path: "Sources/Modules/os"),
		.target(name: "CoreGraphics", path: "Sources/Modules/CoreGraphics"),
		.target(name: "UniformTypeIdentifiers", path: "Sources/Modules/UniformTypeIdentifiers"),
		.target(name: "WiredCore", dependencies: ["os", "AppKit", "CoreGraphics", "UniformTypeIdentifiers", "CryptoKit", "CWired", "CPasswords", "CPictures", "CFileManager"],
			path: ".", exclude: macOnly + unused + systemOnly + ["wired/WiredMac/Localizable.xcstrings", "Sources/Texts"], sources: shared + ["wired/WiredMac/Views/Descriptions.swift", "Sources/Portable", system], swiftSettings: headers + observation),
	]

	// The tests are not part of the repository.
	if exists("Sources/WiredProbe") {
		targets.append(.executableTarget(name: "WiredProbe", dependencies: ["WiredCore"], swiftSettings: headers, linkerSettings: libraries))
	}
}

if isServer {
	// The model of the Mac app with counterparts of its classes in Objective-C, and its tests.
	let models = ["AccountsModel", "ConfigModel", "Prompter", "ServerModel", "StatusModel"].map { "wired/WiredServer/Model/\($0).swift" }
	let portable = ["Sources/Portable/Formats.swift", "Sources/Portable/Pictures.swift", "Sources/Portable/Localization.swift", "wired/WiredMac/Link/BlockingWork.swift",
		"wired/WiredMac/Model/ArrayByID.swift"]
	#if os(Windows)
	let folder = "Sources/Server/Windows"
	let linked: [LinkerSetting] = [.unsafeFlags(["-L\(build)/libwired"])]
		+ ["wired", "advapi32", "gdi32", "iphlpapi", "ole32", "shell32", "user32", "windowscodecs", "ws2_32"].map { .linkedLibrary($0) }
	#else
	let folder = "Sources/Server/Linux"
	let linked: [LinkerSetting] = []
	#endif

	products = []
	targets = [
		.target(name: "AppKit", path: "Sources/Modules/AppKit"),
		.target(name: "os", path: "Sources/Modules/os"),
		.target(name: "WiredServerModel", path: "Sources/Modules/WiredServerModel"),
		.target(name: "WiredFoundation", path: "Sources/Modules/WiredFoundation"),
		.target(name: "CryptoKit", dependencies: [.product(name: "Crypto", package: "swift-crypto")], path: "Sources/Modules/CryptoKit"),
		.systemLibrary(name: "CServer", path: "Sources/CServer"),
		services[1],
		.target(name: "WiredServerKit", dependencies: ["os", "AppKit", "CryptoKit", "WiredServerModel", "WiredFoundation", "CServer", "CPictures",
			.product(name: "CryptoExtras", package: "swift-crypto")], path: ".",
			exclude: others(in: "wired", than: ["WiredMac", "WiredServer"]) + others(in: "wired/WiredMac", than: ["Link", "Model"])
				+ others(in: "wired/WiredServer", than: ["Model", "Views"]) + ["Sources/Texts", "Sources/Server/Texts"],
			sources: models + portable + ["Sources/Server/Core.swift", "Sources/Server/Model", folder], swiftSettings: observation, linkerSettings: linked),
	]

	if exists("tests/WiredServerTests") {
		targets.append(.testTarget(name: "WiredServerTests", dependencies: ["WiredServerKit", "WiredServerModel", "CryptoKit",
			.product(name: "CryptoExtras", package: "swift-crypto")], path: "tests/WiredServerTests"))
	}

	if tepUI != nil {
		let pages = ["AccountsView", "AdvancedPage", "GeneralPage", "MainView", "OverviewView"].map { "wired/WiredServer/Views/\($0).swift" }
			+ ["AccountParts", "LabeledField", "SettingsControls"].map { "wired/WiredMac/Views/\($0).swift" }
		let modules: [Target.Dependency] = ["AppKit", "CryptoKit", "WiredServerModel", "WiredFoundation", "CServer", "CPictures", "CDialogs",
			.product(name: "CryptoExtras", package: "swift-crypto")]
			+ ["TepUI", backend, "SwiftUI", "Charts", "os", "CoreGraphics", "CoreTransferable", "UniformTypeIdentifiers"].map { .product(name: $0, package: "TepUI") }
		let left = others(in: "wired", than: ["WiredMac", "WiredServer"]) + others(in: "wired/WiredMac", than: ["Link", "Model", "Views"])
			+ others(in: "wired/WiredServer", than: ["Model", "Views", "Localizable.xcstrings"]) + ["Sources/Texts", "Sources/Portable/Localization.swift"]
		let sources = models + portable.filter { !$0.hasSuffix("Localization.swift") } + pages
			+ ["Sources/Window/AvatarView.swift", "Sources/Server/Model", "Sources/Server/Window", folder]
		let settings = observation + [.define("WIRED_WINDOW"), .unsafeFlags(["-parse-as-library"])]

		// Core and views are one module here too, in place of those for the tests.
		targets.removeAll { ["WiredServerKit", "WiredServerTests", "os"].contains($0.name) }

		#if os(Windows)
		products.append(.library(name: "WiredServerWindow", type: .dynamic, targets: ["WiredServerWindow"]))
		targets += [
			.target(name: "CDialogs", path: "Sources/CDialogs/windows"),
			.target(name: "WiredServerWindow", dependencies: modules, path: ".",
				exclude: left + ["wired/WiredServer/Localizable.xcstrings", "Sources/Server/Texts"],
				sources: sources + ["Sources/Windows/ErrorLog.swift"], swiftSettings: settings, linkerSettings: linked),
		]
		#else
		targets += [
			.systemLibrary(name: "CDialogs", path: "Sources/CDialogs", pkgConfig: "libadwaita-1", providers: [.apt(["libadwaita-1-dev"])]),
			.executableTarget(name: "WiredServerWindow", dependencies: modules, path: ".", exclude: left, sources: sources,
				resources: [.copy("wired/WiredServer/Localizable.xcstrings"), .copy("packages/com.zanka.WiredClassicServer.png")]
					+ ["de", "en", "fr", "it", "ja"].map { .copy("Sources/Server/Texts/\($0).lproj") },
				swiftSettings: settings),
		]
		#endif
	}
}

let package = Package(name: "WiredMultiplatform", defaultLocalization: isServer ? "en" : nil, products: products, dependencies: dependencies, targets: targets)
