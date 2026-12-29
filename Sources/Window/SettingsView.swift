import SwiftUI

/// The counterpart of Views/SettingsView.swift, with the pages that this application has something for.
struct SettingsView: View {
	enum Page: CaseIterable, Identifiable {
		case general, profile, bookmarks, connections, chat, notifications, files, trackers

		var id: Self { self }

		var title: LocalizedStringKey {
			switch self {
			case .general: "General"
			case .profile: "Profile"
			case .bookmarks: "Bookmarks"
			case .connections: "Connections"
			case .chat: "Chat"
			case .files: "Files"
			case .notifications: "Notifications"
			case .trackers: "Trackers"
			}
		}

		var symbolName: String {
			switch self {
			case .general: "gearshape"
			case .profile: "person.crop.circle"
			case .bookmarks: "bookmark"
			case .connections: "cable.connector"
			case .chat: "bubble.left"
			case .files: "folder"
			case .notifications: "bell"
			case .trackers: "globe"
			}
		}
	}

	static let size = CGSize(width: 800, height: 600)

	let model: AppModel
	let updates: Updates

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
		// The window can be made smaller and larger here.
		.frame(minWidth: 660, maxWidth: .infinity, minHeight: 440, maxHeight: .infinity)
	}

	@ViewBuilder
	private var content: some View {
		switch page {
		case .general: GeneralSettings(language: model.language, updates: updates)
		case .profile: ProfileSettings(settings: model.settings, edits: model.unfinishedEdits)
		case .bookmarks: BookmarkSettings(model: model, settings: model.settings)
		case .connections: ConnectionSettings(settings: model.settings)
		case .chat: ChatSettings(settings: model.settings, edits: model.unfinishedEdits)
		case .files: FileSettings(settings: model.settings)
		case .notifications: EventSettings(settings: model.settings)
		case .trackers: TrackerSettings(model: model, settings: model.settings)
		}
	}
}

private struct GeneralSettings: View {
	let language: AppLanguage
	@Bindable var updates: Updates

	var body: some View {
		Form {
			LanguageSection(language: language)

			Section {
				SettingsToggle("Tell me about new versions of Wired Classic", isOn: $updates.isOn)
			} footer: {
				SettingsNote("Once a day, this asks GitHub for the newest version. Nothing else is sent, and nothing is downloaded.")
			}
		}
	}
}

private struct ProfileSettings: View {
	@Bindable var settings: Settings
	let edits: UnfinishedEdits

	@State private var choosesPicture = false
	@State private var isUnreadable = false
	@State private var reading: Task<Void, Never>?

	var body: some View {
		Form {
			Section {
				HStack(spacing: 14) {
					AvatarView(nick: settings.profile.nick, icon: settings.profile.image.flatMap(Icon.init), size: 64)

					Button("Choose Picture…") { choosesPicture = true }

					if settings.profile.image != nil {
						Button("Remove Picture") {
							reading?.cancel()
							settings.profile.image = nil
						}
					}
				}
			}

			Section {
				DeferredField(title: "Nick", value: $settings.profile.nick, prompt: Text(verbatim: NSUserName()), edits: edits)
				DeferredField(title: "Status", value: $settings.profile.status, prompt: Text(verbatim: ""), edits: edits)
			} footer: {
				SettingsNote("Everyone on the server sees these. A bookmark can have its own nick and status.")
			}
		}
		.fileImporter(isPresented: $choosesPicture, allowedContentTypes: [.image]) { result in
			guard let url = try? result.get() else { return }

			reading?.cancel()
			reading = Task {
				let data = await Icon.data(from: url)

				guard !Task.isCancelled else { return }

				if let data {
					settings.profile.image = data
				} else {
					isUnreadable = true
				}
			}
		}
		.alert("The picture can't be read", isPresented: $isUnreadable) {}
	}
}

private struct FileSettings: View {
	@Bindable var settings: Settings

	@State private var choosesFolder = false

	var body: some View {
		Form {
			Section {
				LabeledContent("Download folder") {
					HStack {
						Text(verbatim: settings.downloadFolder.shownPath)
							.lineLimit(1)
							.truncationMode(.middle)
							.help(settings.downloadFolder.shownPath)
						Button("Choose…") { choosesFolder = true }
					}
				}

				Picker("Show Files As", selection: $settings.filesStyle) {
					Text("List").tag(FilesStyle.list)
					Text("Columns").tag(FilesStyle.columns)
				}
			}

			Section {
				Picker("Save chats as", selection: $settings.savesRichText) {
					Text("Plain Text").tag(false)
					Text("Rich Text (RTF)").tag(true)
				}
			}

			Section {
				SettingsToggle("Load one file after the other", isOn: $settings.queuesTransfers)
				SettingsToggle("Remove finished transfers from the list", isOn: $settings.removesFinishedTransfers)
			}
		}
		.fileImporter(isPresented: $choosesFolder, allowedContentTypes: [.folder]) { result in
			if let url = try? result.get() {
				settings.downloadFolder = url
			}
		}
	}
}

private extension URL {
	/// In the sandbox of a Flatpak a chosen folder has another place, which tells the user nothing but its name.
	var shownPath: String {
		#if os(Windows)
		path.replacing("/", with: "\\")
		#else
		path.hasPrefix("/run/user/") ? lastPathComponent : path
		#endif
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
