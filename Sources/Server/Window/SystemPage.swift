import SwiftUI
import WiredServerModel

/// Starting at login, the data folder, further folders, the log, old clients, backups and resets.
struct SystemPage: View {
	let model: ServerModel
	@Bindable var config: ConfigModel

	@State private var keepsAwake = KeepAwake.isOn
	@State private var folders = FurtherFolders()

	var body: some View {
		Form {
			Section {
				SettingsToggle("Start automatically at login",
					isOn: Binding(get: { config.startsAtLogin }, set: { value in Task { config.setStartsAtLogin(value) } }))
				SettingsToggle("Keep the computer awake while the server runs", isOn: Binding(get: { keepsAwake }, set: { value in
					keepsAwake = value
					model.attempt { try KeepAwake.set(value) }
					keepsAwake = KeepAwake.isOn
				}))
			} footer: {
				SettingsNote("The server keeps running when you quit this application. It runs with your rights: it can only share files that you can open yourself.")
			}

			Section {
				LabeledContent("Data folder") {
					Text(verbatim: (WCDataPath() as NSString).abbreviatingWithTildeInPath)
						.textSelection(.enabled)
				}
				.accessibilityElement(children: .combine)
				Button("Show Data Folder") { model.showDataFolder() }
			}

			Section {
				ForEach(folders.links) { link in
					LabeledContent {
						HStack {
							Text(verbatim: (link.target as NSString).abbreviatingWithTildeInPath)
							Button("Remove Folder", systemImage: "minus.circle") {
								model.attempt { try folders.remove(link) }
							}
							.labelStyle(.iconOnly)
							.buttonStyle(.borderless)
							.help("Remove Folder")
						}
					} label: {
						Text(verbatim: link.name)
					}
				}

				Button("Add Folder…", action: addFolder)
			} header: {
				Text("Further Folders")
			} footer: {
				SettingsNote("They appear beside the shared files. Whoever may change files can also change those in them.")
			}

			Section("Log") {
				PathField("Log file", label: String(localized: "Log file"), path: $config.logFile)
				Button("Select…", action: chooseLogFile)
					.accessibilityLabel("Select Log File…")
				SettingsToggle("Limit the number of lines", isOn: $config.limitsLog)
				SettingsField("Lines", text: $config.logLines)
					.disabled(!config.limitsLog)
			}

			Section("Old Clients") {
				SettingsToggle("Let old clients connect (TLS 1.0 and 1.1)", isOn: $config.allowsLegacyTLS)
				SettingsNote("For clients that know nothing newer, such as those from 2011. Their encryption is outdated and they don't check the certificate, so somebody between client and server can steal logins, also those of administrators, and then control the server. Use it only for people who can't use a newer client.")
			}

			BackupSection(model: model)
			ResetSection(model: model)
		}
		.formStyle(.grouped)
		.disabled(!config.isRead)
		.onChange(of: config.filesPath, initial: true) { folders.read(in: config.filesPath) }
	}

	private func addFolder() {
		guard let path = config.filesPath else { return }

		let panel = NSOpenPanel()

		panel.canChooseDirectories = true
		panel.canChooseFiles = false
		choose(panel) { url in
			model.attempt { try folders.add(url.path, in: path) }
		}
	}

	private func chooseLogFile() {
		let panel = NSSavePanel()
		let url = URL(filePath: WCExpandWiredPath(config.logFile))

		panel.directoryURL = url.deletingLastPathComponent()
		panel.nameFieldStringValue = url.lastPathComponent
		choose(panel) { config.logFile = $0.path }
	}
}
