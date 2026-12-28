import SwiftUI

/// The counterpart of Views/SettingsView.swift, with the pages that this application has something for.
struct SettingsView: View {
	enum Page: CaseIterable, Identifiable {
		case profile, bookmarks, connections

		var id: Self { self }

		var title: LocalizedStringKey {
			switch self {
			case .profile: "Profile"
			case .bookmarks: "Bookmarks"
			case .connections: "Connections"
			}
		}

		var symbolName: String {
			switch self {
			case .profile: "person.crop.circle"
			case .bookmarks: "bookmark"
			case .connections: "cable.connector"
			}
		}
	}

	static let size = CGSize(width: 800, height: 600)

	let model: AppModel

	private var page: Page { model.settingsPage }

	var body: some View {
		HStack(spacing: 0) {
			List(Page.allCases, selection: Binding(get: { page }, set: { model.settingsPage = $0 ?? page })) { page in
				Label(page.title, systemImage: page.symbolName)
			}
			.listStyle(.sidebar)
			.frame(width: 190)

			Divider()

			VStack(alignment: .leading, spacing: 0) {
				Text(page.title)
					.font(.title2.bold())
					.accessibilityAddTraits(.isHeader)
					.padding(.horizontal, 20)
					.padding(.top, 18)

				content
					.formStyle(.grouped)
			}
			.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
		}
		.frame(width: Self.size.width, height: Self.size.height)
	}

	@ViewBuilder
	private var content: some View {
		switch page {
		case .profile: ProfileSettings(settings: model.settings)
		case .bookmarks: BookmarkSettings(model: model, settings: model.settings)
		case .connections: ConnectionSettings(settings: model.settings)
		}
	}
}

private struct ProfileSettings: View {
	@Bindable var settings: Settings

	var body: some View {
		Form {
			Section {
				TextField("Nick", text: $settings.profile.nick, prompt: Text(verbatim: NSUserName()))
					.accessibilityLabel("Nick")
				TextField("Status", text: $settings.profile.status, prompt: Text(verbatim: ""))
					.accessibilityLabel("Status")
			} footer: {
				SettingsNote("Everyone on the server sees these. A bookmark can have its own nick and status.")
			}
		}
	}
}

private struct ConnectionSettings: View {
	@Bindable var settings: Settings

	var body: some View {
		Form {
			Section {
				SettingsToggle("Connect again after a lost connection", isOn: $settings.reconnectsAutomatically)
			} footer: {
				SettingsNote("This is for all servers. Without it, a bookmark can still have this setting for itself.")
			}

			Section {
				SettingsToggle("Ask before disconnecting", isOn: $settings.confirmsDisconnect)
			}
		}
	}
}
