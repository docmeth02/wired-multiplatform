#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import SwiftUI

/// Looks for new versions of this application once a day and tells about each of them once. Nothing is downloaded.
@MainActor @Observable
final class Updates {
	private struct Release: Decodable {
		var tag_name: String
		var draft: Bool
	}

	private enum Key {
		static let isOff = "IgnoresUpdates"
		static let told = "ToldVersion"
		static let lastLook = "LastLookForUpdates"
	}

	static let page = URL(string: "https://github.com/docmeth02/wired-multiplatform/releases")!
	private static let releases = URL(string: "https://api.github.com/repos/docmeth02/wired-multiplatform/releases?per_page=10")!
	private static let pause: TimeInterval = 24 * 60 * 60

	static var current: Version? {
		(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String).flatMap(Version.init)
	}

	/// A version to tell about.
	var found: Version?

	var isOn: Bool {
		didSet { defaults.set(!isOn, forKey: Key.isOff) }
	}

	@ObservationIgnored private let defaults: UserDefaults

	init(defaults: UserDefaults) {
		self.defaults = defaults
		isOn = !defaults.bool(forKey: Key.isOff)
	}

	func look() async {
		guard let current = Self.current else { return }

		while !Task.isCancelled {
			let sinceLastLook = Date.now.timeIntervalSince(defaults.object(forKey: Key.lastLook) as? Date ?? .distantPast)

			// The clock may have been set back.
			if (0..<Self.pause).contains(sinceLastLook) {
				try? await Task.sleep(for: .seconds(Self.pause - sinceLastLook))
				continue
			}

			defaults.set(Date.now, forKey: Key.lastLook)

			guard isOn, let newest = try? await Self.newest(than: current), isOn else { continue }

			if newest > (defaults.string(forKey: Key.told).flatMap(Version.init) ?? current) {
				defaults.set(newest.text, forKey: Key.told)
				found = newest
			}
		}
	}

	/// Without an answer there is nothing to tell: the next one comes tomorrow.
	private static func newest(than current: Version) async throws -> Version? {
		// Tests have a list of their own.
		let source = ProcessInfo.processInfo.environment["WIRED_RELEASES"].flatMap(URL.init) ?? releases
		var request = URLRequest(url: source)

		// GitHub refuses requests without a name.
		request.setValue("Wired Classic/\(current.text)", forHTTPHeaderField: "User-Agent")

		let (data, _) = try await URLSession.shared.data(for: request)

		return try JSONDecoder().decode([Release].self, from: data).filter { !$0.draft }.compactMap { Version($0.tag_name) }.filter { $0 > current }.max()
	}
}

struct UpdateNotice: ViewModifier {
	@Bindable var updates: Updates

	@Environment(\.openURL) private var openURL

	func body(content: Content) -> some View {
		content
			.task { await updates.look() }
			.alert("A new version is available.", isPresented: Binding(get: { updates.found != nil }, set: { if !$0 { updates.found = nil } }),
				presenting: updates.found) { _ in
				Button("Show Download Page") { openURL(Updates.page) }
				Button("Later", role: .cancel) {}
			} message: { version in
				Text("Wired Classic \(version.text) can be downloaded. This is version \(Updates.current?.text ?? "").")
			}
	}
}
