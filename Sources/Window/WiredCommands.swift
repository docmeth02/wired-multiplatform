import SwiftUI

/// The counterpart of Views/WiredCommands.swift, with what this application has pages for.
struct WiredCommands: Commands {
	let model: AppModel

	private var session: Session? { model.shownSession?.session }

	private var isConnected: Bool { session?.isConnected == true }

	private var transcript: TranscriptController? { model.shownChat?.transcriptController }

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

		CommandGroup(after: .textEditing) {
			Section {
				Button("Find…") { transcript?.find() }
					.keyboardShortcut("f")
				Button("Find Next") { transcript?.findNext(forward: true) }
					.keyboardShortcut("g")
				Button("Find Previous") { transcript?.findNext(forward: false) }
					.keyboardShortcut("g", modifiers: [.command, .shift])
			}
			.disabled(transcript == nil)
		}

		CommandGroup(before: .sidebar) {
			Button("Reload", action: model.reload)
				.keyboardShortcut("l")
				.disabled(!model.canReload)
		}

		CommandMenu("Format") {
			FormatMenu(formatter: model.formatting.formatter)
		}

		CommandMenu("Server") {
			Button("Chat") { show(.chat) }
				.keyboardShortcut("t")
				.disabled(session == nil)
			Button("Messages") { show(.messages) }
				.keyboardShortcut("e")
				.disabled(session == nil)

			if session?.usesBoards == true {
				Button("Boards") { show(.boards) }
					.keyboardShortcut("n")
			}

			if session?.hasNews != false {
				Button("News") { show(.news) }
					.keyboardShortcut(session?.usesBoards == true ? nil : KeyboardShortcut("n"))
					.disabled(session == nil)
			}

			Button("Files") { show(.files) }
				.keyboardShortcut("f", modifiers: [.command, .option])
				.disabled(session == nil)
			Button("Accounts") { show(.accounts) }
				.keyboardShortcut("u")
				.disabled(session?.canManageAccounts != true)
			extensionPages

			Divider()

			if let session, session.usesBoards {
				Button("New Topic…") { model.sheet = session.boards.selectedBoard.map { .newTopic(session, $0) } }
					.keyboardShortcut("p")
					.disabled(!isConnected || model.shownSession?.page != .boards || session.boards.selectedBoard?.board.canStartTopics != true)
			}

			if session?.hasNews != false {
				Button("Post News…") { model.sheet = session.map(AppModel.Sheet.newsPost) }
					.keyboardShortcut(session?.usesBoards == true ? nil : KeyboardShortcut("p"))
					.disabled(!isConnected || session?.privileges.postNews != true)
			}

			Button("Broadcast…") { model.sheet = session.map(AppModel.Sheet.broadcast) }
				.keyboardShortcut("b", modifiers: [.command, .shift])
				.disabled(!isConnected || session?.privileges.broadcast != true)
			ClearMessagesButton(model: model, session: session)

			if session?.hasNews != false {
				ClearNewsButton(model: model, session: session)
			}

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

			if let session {
				OwnAccountActions(model: model, session: session)
			}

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

		fileCommands

		CommandMenu("Chat") {
			Button("Get Info") { session?.inspect(model.shownChat?.selectedPerson) }
				// While the user writes, this key makes the text italic.
				.keyboardShortcut(model.formatting.formatter == nil ? KeyboardShortcut("i") : nil)
				.disabled(model.shownChat?.selectedPerson == nil || session?.canInspect != true)
			Button("Topic…") {
				if let session, let chat = model.shownChat {
					model.sheet = .topic(session, chat)
				}
			}
			.keyboardShortcut("t", modifiers: [.command, .shift])
			.disabled(model.shownChat == nil)
			Button("Save Chat…") {
				if let session {
					model.shownChat?.save(named: session.name, settings: session.settings)
				}
			}
			.keyboardShortcut("s", modifiers: [.command, .shift])
			.disabled(model.shownChat == nil)

			if let session {
				chatActions(of: session)
			}
		}
	}

	/// The pages that only servers for Wired 1.2 have, for those who may use them.
	@ViewBuilder
	private var extensionPages: some View {
		if session?.has(.newFiles) == true {
			Button("New Files") { show(.newFiles) }
		}

		if session?.has(.connects) == true {
			Button("Last Connects") { show(.connects) }
		}

		if session?.has(.codes) == true {
			Button("Invitation Codes") { show(.codes) }
		}

		if session?.has(.applications) == true {
			Button("Applications") { show(.applications) }
		}

		if session?.has(.pages) == true {
			Button("Sysop Pages") { show(.pages) }
		}

		if session?.has(.monitor) == true {
			Button("Monitor") { show(.monitor) }
		}

		if session?.has(.eventLog) == true {
			Button("Event Log") { show(.eventLog) }
		}

		if session?.has(.serverSettings) == true {
			Button("Server Settings") { show(.serverSettings) }
		}
	}

	/// What can be done with the selected user, a private chat and an invitation.
	@ViewBuilder
	private func chatActions(of session: Session) -> some View {
		if let chat = model.shownChat, session.hasChangeableLines(chat) {
			LineCommands(model: model, session: session, chat: chat)
		}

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

	@CommandsBuilder
	private var fileCommands: some Commands {
		let actions = session.map { FileActions(model: model, session: $0) }
		let page = model.shownSession?.page
		let files = (page == .files ? session?.files.selectedFiles : page == .search ? session?.search.selectedFiles : nil) ?? []
		let details = page == .search ? session?.search.details : session?.files.details
		let showsFiles = page == .files || page == .search

		CommandMenu("Files") {
			Button("Back") { session?.files.goBack() }
				.keyboardShortcut(.leftArrow, modifiers: .option)
				.disabled(page != .files || session?.files.canGoBack != true)
			Button("Forward") { session?.files.goForward() }
				.keyboardShortcut(.rightArrow, modifiers: .option)
				.disabled(page != .files || session?.files.canGoForward != true)
			Button("Enclosing Folder") { session?.files.goUp() }
				.keyboardShortcut(.upArrow, modifiers: .option)
				.disabled(page != .files || session?.files.folder == RemotePath.root)

			Divider()

			Button("New Folder…") { model.sheet = session.map { .newFolder($0, folder: $0.files.folder) } }
				.keyboardShortcut("n", modifiers: [.command, .shift])
				.disabled(page != .files || actions?.canCreateFolder != true)
			Button("Upload…") { actions?.chooseUploads() }
				.keyboardShortcut("u", modifiers: [.command, .shift])
				.disabled(page != .files || actions?.canUpload != true)
			Button("Upload Folder…") { actions?.chooseUploadedFolder() }
				.disabled(page != .files || actions?.canUpload != true || actions?.canCreateFolder != true)

			Divider()

			Button("Open") { files.first.map { actions?.open($0) } }
				.keyboardShortcut("o")
				.disabled(actions?.canOpen(files) != true)
			Button("Show in Files") { files.first.map { actions?.showInFiles($0.path) } }
				.disabled(page != .search || files.count != 1)
			Button("Copy Name") { actions?.copyNames(of: files) }
				.disabled(files.isEmpty)
			Button("Preview") { actions?.preview(files) }
				.keyboardShortcut("y", modifiers: [.command, .shift])
				.disabled(actions?.canPreview(files) != true)
			Button("Download") { actions?.download(files) }
				.keyboardShortcut("d", modifiers: [.command, .shift])
				.disabled(actions?.canDownload(files) != true)
			Button(details?.isShown == true && showsFiles ? "Hide Info" : "Get Info") { details?.isShown.toggle() }
				.disabled(!showsFiles)
			Button("Delete…") { actions?.delete(files) }
				.disabled(actions?.canDelete(files) != true)
		}
	}

	private func show(_ page: SessionPage) {
		if let session {
			model.show(page, of: session)
		}
	}
}
