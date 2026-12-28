import SwiftUI

/// The counterpart of Views/WiredCommands.swift, with what this application has pages for.
struct WiredCommands: Commands {
	let model: AppModel

	private var session: Session? { model.shownSession?.session }

	private var isConnected: Bool { session?.isConnected == true }

	var body: some Commands {
		CommandGroup(replacing: .newItem) {
			Button("Connect…") { model.show(.start) }
				.keyboardShortcut("k")
			Button("Add Tracker…") { model.sheet = .newTracker(address: "") }
			Button("Add Bookmark", action: model.addShownBookmark)
				.disabled(!model.canAddShownBookmark)

			Divider()

			Button("Trackers", action: model.showTrackers)
				.keyboardShortcut("r")
		}

		CommandGroup(before: .sidebar) {
			Button("Reload", action: model.reload)
				.keyboardShortcut("l")
				.disabled(!model.canReload)
		}

		CommandMenu("Server") {
			Button("Chat") { show(.chat) }
				.keyboardShortcut("t")
				.disabled(session == nil)
			Button("Messages") { show(.messages) }
				.keyboardShortcut("e")
				.disabled(session == nil)
			Button("News") { show(.news) }
				.keyboardShortcut("n")
				.disabled(session == nil)
			Button("Files") { show(.files) }
				.keyboardShortcut("f", modifiers: [.command, .option])
				.disabled(session == nil)
			Button("Accounts") { show(.accounts) }
				.keyboardShortcut("u")
				.disabled(session?.canManageAccounts != true)

			Divider()

			Button("Post News…") { model.sheet = session.map(AppModel.Sheet.newsPost) }
				.keyboardShortcut("p")
				.disabled(!isConnected || session?.privileges.postNews != true)
			Button("Broadcast…") { model.sheet = session.map(AppModel.Sheet.broadcast) }
				.keyboardShortcut("b", modifiers: [.command, .shift])
				.disabled(!isConnected || session?.privileges.broadcast != true)
			ClearMessagesButton(model: model, session: session)
			ClearNewsButton(model: model, session: session)

			Divider()

			// The arrows with two more keys belong to the desktop on Linux.
			Button("Next Server") { model.showOtherSession(forward: true) }
				.keyboardShortcut(.pageDown)
				.disabled(model.sessions.count < 2)
			Button("Previous Server") { model.showOtherSession(forward: false) }
				.keyboardShortcut(.pageUp)
				.disabled(model.sessions.count < 2)

			Divider()

			Button("Server Info") { model.sheet = session.map(AppModel.Sheet.serverInfo) }
				.keyboardShortcut("i", modifiers: [.command, .shift])
				.disabled(session == nil)
			ReconnectToggle(settings: model.settings, bookmarkID: session?.bookmarkID)
			Button("Connect Again") { session?.reconnect() }
				.keyboardShortcut("k", modifiers: [.command, .shift])
				.disabled(session == nil || isConnected)
			Button(session == nil || isConnected ? "Disconnect" : "Close") {
				session.map(model.disconnect)
			}
			.keyboardShortcut("d")
			.disabled(session == nil)
		}

		CommandMenu("Bookmarks") {
			if model.settings.bookmarks.isEmpty {
				Text("No Bookmarks")
			}

			ForEach(Array(model.settings.bookmarks.enumerated()), id: \.element.id) { index, bookmark in
				Button(bookmark.label) { model.open(bookmark) }
					.keyboardShortcut(index < 9 ? KeyboardShortcut(KeyEquivalent(Character("\(index + 1)"))) : nil)
					.disabled(!model.canOpen(bookmark))
			}
		}

		CommandMenu("Chat") {
			Button("Get Info") { session?.inspect(model.shownChat?.selectedPerson) }
				.keyboardShortcut("i")
				.disabled(model.shownChat?.selectedPerson == nil || session?.canInspect != true)
			Button("Topic…") {
				if let session, let chat = model.shownChat {
					model.sheet = .topic(session, chat)
				}
			}
			.keyboardShortcut("t", modifiers: [.command, .shift])
			.disabled(model.shownChat == nil)

			if let session {
				chatActions(of: session)
			}
		}
	}

	/// What can be done with the selected user, a private chat and an invitation.
	@ViewBuilder
	private func chatActions(of session: Session) -> some View {
		if let person = model.shownChat?.selectedPerson {
			Section(person.nick) {
				PersonActions(model: model, session: session, person: person, showsInfo: false)
			}
		}

		if let chat = model.shownChat, !chat.isPublic {
			Section("Private Chat") {
				InviteMenu(session: session, chat: chat)
				Button(chat.hasEnded ? "Close" : "Leave") { model.leave(chat, of: session) }
			}
		}

		InvitationSections(session: session, invitations: session.invitations)
	}

	private func show(_ page: SessionPage) {
		if let session {
			model.show(page, of: session)
		}
	}
}
