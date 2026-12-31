import SwiftUI

/// See Views/BackupSection.swift of the Mac app. There, the panel asks whether the shared files are included.
struct BackupSection: View {
	let model: ServerModel

	private enum Size: Equatable {
		case unknown, counting
		case bytes(UInt64)
	}

	@State private var includesFiles = BackupChoices.includesFiles
	@State private var size = Size.counting

	var body: some View {
		Section {
			VStack(alignment: .leading, spacing: 6) {
				Button("Back Up Server…") { Task { await model.backUp() } }
				SettingsNote("Settings, accounts, chat, boards, news, pictures, bans and the certificate, and also the shared files if you want. The server keeps running.")
			}

			SettingsToggle("Include the shared files", isOn: Binding(get: { includesFiles }, set: {
				includesFiles = $0
				BackupChoices.includesFiles = $0
			}))

			if includesFiles {
				Text(sizeText)
					.font(.callout)
					.foregroundStyle(.secondary)
					.task { await findSize() }
			}

			VStack(alignment: .leading, spacing: 6) {
				Button("Restore from Backup…") { Task { await model.restore() } }
				SettingsNote("The server becomes the one of the backup, also on another Mac. You see what is in the backup before anything changes.")
				SettingsNote("A backup is a folder whose name ends with “.wiredbackup”.")
			}
		} header: {
			Text("Backup")
		} footer: {
			SettingsNote("A backup has the password hashes of all accounts and the private key of the server. Keep it in a safe place.")
		}
	}

	private var sizeText: String {
		switch size {
		case .unknown: String(localized: "Their size can’t be found out.")
		case .counting: String(localized: "Finding out their size…")
		case .bytes(let count): String(localized: "Their size: \(Files.formatted(count))")
		}
	}

	/// It ends early if the section is left.
	private func findSize() async {
		let counting = Task.detached(priority: .utility) { try ServerBackup.sizeOfFiles() }

		size = .counting

		let count = await withTaskCancellationHandler { try? await counting.value } onCancel: { counting.cancel() }

		if !Task.isCancelled {
			size = count.map { .bytes($0) } ?? .unknown
		}
	}
}

/// What the user has chosen for the last backup.
@MainActor
enum BackupChoices {
	private static let folderKey = "BackupFolder", filesKey = "BackupIncludesFiles"

	static var includesFiles: Bool {
		get { UserDefaults.standard.bool(forKey: filesKey) }
		set { UserDefaults.standard.set(newValue, forKey: filesKey) }
	}

	static var folder: URL? {
		get {
			UserDefaults.standard.string(forKey: folderKey).map { URL(filePath: $0) }.flatMap { Files.isFolder($0.path) ? $0 : nil }
				?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
		}
		set { UserDefaults.standard.set(newValue?.path, forKey: folderKey) }
	}

	/// The name that was suggested has no slashes and colons any more.
	static func usableName(_ name: String) -> String {
		#if os(Windows)
		String(name.map { "<>\"\\|?*".contains($0) ? "-" : $0 })
		#else
		name
		#endif
	}
}
