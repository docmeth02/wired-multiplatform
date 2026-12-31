import Foundation

// What the dialogs say about a reset and a restore, as in Views/Alerts.swift of the Mac app.

extension ServerReset.Kind {
	var question: String {
		switch self {
		case .settings: String(localized: "Do you want to restore the default settings?")
		case .accounts: String(localized: "Do you want to reset the accounts and permissions?")
		case .server: String(localized: "Do you want to reset the whole server?")
		}
	}

	/// What is different afterwards, and what somebody could expect to be gone.
	func explanation(for contents: ServerReset.Contents) -> String {
		let guest: String? = switch contents.guest {
		case .none: nil
		case .open: String(localized: "“guest” can log in without a password and download files.")
		case .closed: String(localized: "“guest” had a password and is not created again.")
		}
		let password = String(localized: "You choose a new password for “admin” in the next step.")

		let sentences: [String?] = switch self {
		case .settings:
			[String(localized: "The port, the address, the folders and the certificate stay as they are, and so does how long the server keeps chat, pictures and events. Accounts, chat and boards are not changed.")]
		case .accounts:
			[contents.guest == .open ? String(localized: "Only “admin”, “guest” and the groups of a new server are left.")
				: String(localized: "Only “admin” and the groups of a new server are left."), guest, password,
				String(localized: "The settings, the chat, the pictures and the bans stay, and so do the boards with what was set there for these accounts and groups, the invitation codes of “admin” and the applications for accounts.")]
		case .server:
			[String(localized: "Everything is as on a new server afterwards, except for the port, the address, the folders and the certificate."), guest, password,
				contents.attachments.map { String(localized: "The pictures in the folder “\($0)” among the shared files stay there.") }]
		}

		return sentences.compactMap { $0 }.joined(separator: " ")
	}

	/// What is moved away, in numbers.
	func list(of contents: ServerReset.Contents) -> String {
		func number(_ count: Int?) -> String { count.map { $0.formatted() } ?? String(localized: "can’t be counted") }

		let settings = [String(localized: "Settings that change: \(number(contents.settings))")]
		let accounts = [String(localized: "Accounts: \(number(contents.accounts))"), String(localized: "Groups: \(number(contents.groups))")]

		switch self {
		case .settings: return settings.joined(separator: "\n")
		case .accounts: return accounts.joined(separator: "\n")
		case .server:
			return (accounts + [
				String(localized: "Boards, also that of the news: \(number(contents.boards))"),
				String(localized: "Topics and replies: \(number(contents.posts))"),
				String(localized: "Lines of the stored chat: \(number(contents.lines))"),
				String(localized: "Pictures: \(number(contents.pictures))"),
				String(localized: "Bans: \(number(contents.bans))"),
			] + settings).joined(separator: "\n")
		}
	}
}

extension ServerRestore.Contents {
	/// What is in the backup. A server from before 2.1 had no boards.
	var list: String {
		func number(_ count: Int?) -> String { count.map { $0.formatted() } ?? String(localized: "can’t be counted") }

		return ([
			String(localized: "Made on \(date.formatted(date: .long, time: .shortened)) with version \(version)"),
			"",
			String(localized: "Accounts: \(number(counts.accounts))"),
			String(localized: "Groups: \(number(counts.groups))"),
			counts.boards.map { String(localized: "Boards, also that of the news: \(number($0))") },
			counts.posts.map { String(localized: "Topics and replies: \(number($0))") },
			counts.pictures.map { String(localized: "Pictures: \(number($0))") },
			String(localized: "Bans: \(number(counts.bans))"),
			includesFiles ? String(localized: "Shared files: are in the backup") : String(localized: "Shared files: are not in the backup"),
			String(localized: "Shared folder afterwards: \((filesPath as NSString).abbreviatingWithTildeInPath)"),
		] as [String?]).compactMap { $0 }.joined(separator: "\n")
	}

	/// Who can reach what afterwards. The addresses are from the backup, and must not push everything else out of sight.
	var effects: String {
		let trackers = newTrackers.prefix(3).map { $0.count > 60 ? $0.prefix(60) + "…" : $0 } + (newTrackers.count > 3 ? ["…"] : [])

		return ([
			String(localized: "The accounts of the backup can then use the shared folder, each with its rights."),
			trackers.isEmpty ? nil : String(localized: "Unlike now, the server will announce itself to trackers: \(trackers.joined(separator: ", "))"),
			isNewInLocalNetwork ? String(localized: "Unlike now, the server will announce itself in the local network.") : nil,
		] as [String?]).compactMap { $0 }.joined(separator: "\n")
	}
}
