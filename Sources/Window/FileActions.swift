import Observation
import SwiftUI
import UniformTypeIdentifiers

/// The counterpart of Model/FileActions.swift: what the user can do with files, for buttons and menus.
@MainActor
struct FileActions {
	struct Item: Identifiable {
		var title: String
		var isEnabled = true
		var perform: () -> Void

		var id: String { title }
	}

	let model: AppModel
	let session: Session

	private var files: Files { session.files }

	private var privileges: Privileges { session.privileges }

	// MARK: - Actions

	func canDownload(_ files: [RemoteFile]) -> Bool {
		session.isConnected && privileges.download && !files.isEmpty
	}

	func download(_ files: [RemoteFile]) {
		guard canDownload(files) else { return }

		files.forEach { session.transfers.download($0) }
	}

	func canOpen(_ files: [RemoteFile]) -> Bool {
		files.count == 1 && (files[0].isFolder || canDownload(files))
	}

	/// Opens a folder, or downloads a file.
	func open(_ file: RemoteFile) {
		if file.isFolder {
			model.show(.files, of: session)
			files.open(file.path)
		} else {
			download([file])
		}
	}

	func canPreview(_ files: [RemoteFile]) -> Bool {
		files.count == 1 && canDownload(files) && PreviewKind(files[0])?.canBeShown == true
	}

	func preview(_ files: [RemoteFile]) {
		if canPreview(files) {
			session.transfers.preview(files[0])
		}
	}

	func canDelete(_ files: [RemoteFile]) -> Bool {
		session.isConnected && privileges.deleteFiles && !files.isEmpty
	}

	/// Asks before the files are deleted.
	func delete(_ files: [RemoteFile]) {
		if canDelete(files) {
			model.question = .delete(files, session)
		}
	}

	func copyNames(of files: [RemoteFile]) {
		NSPasteboard.general.clearContents()
		NSPasteboard.general.setString(files.map(\.name).joined(separator: "\n"), forType: .string)
	}

	/// Shows a file in the folder that contains it.
	func showInFiles(_ path: String) {
		model.show(.files, of: session)
		files.open(RemotePath.parent(of: path), selecting: path)
	}

	/// Selects the files, which are perhaps only clicked, because the details are those of the selection.
	private func showInfo(of files: [RemoteFile], isSearch: Bool) {
		let details = isSearch ? session.search.details : self.files.details

		if Set(details.files.map(\.path)) != Set(files.map(\.path)) {
			if isSearch {
				session.search.selection = Set(files.map(\.path))
			} else {
				self.files.select(files)
			}
		}

		details.isShown = true
	}

	/// The menu of files in a folder, or of the results of a search. Without files, it is that of the folder.
	func menu(for files: [RemoteFile], isSearch: Bool) -> [[Item]] {
		guard !files.isEmpty else {
			return isSearch ? [] : [
				[Item(title: String(localized: "New Folder…"), isEnabled: canCreateFolder) { model.sheet = .newFolder(session, folder: session.files.folder) },
					Item(title: String(localized: "Upload…"), isEnabled: canUpload, perform: chooseUploads),
					Item(title: String(localized: "Upload Folder…"), isEnabled: canUpload && canCreateFolder, perform: chooseUploadedFolder)],
				[Item(title: String(localized: "Reload"), isEnabled: session.isConnected, perform: self.files.reload)],
			]
		}

		var items = [[Item(title: String(localized: "Download"), isEnabled: canDownload(files)) { download(files) }]]

		if files.count == 1, files[0].isFolder {
			items[0].insert(Item(title: String(localized: "Open")) { open(files[0]) }, at: 0)
		}

		if files.count == 1, PreviewKind(files[0])?.canBeShown == true {
			items[0].append(Item(title: String(localized: "Preview"), isEnabled: canPreview(files)) { preview(files) })
		}

		if isSearch, files.count == 1 {
			items[0].append(Item(title: String(localized: "Show in Files")) { showInFiles(files[0].path) })
		}

		items.append([
			Item(title: String(localized: "Get Info")) { showInfo(of: files, isSearch: isSearch) },
			Item(title: String(localized: "Copy Name")) { copyNames(of: files) },
		])

		if privileges.deleteFiles {
			items.append([Item(title: String(localized: "Delete…"), isEnabled: canDelete(files)) { delete(files) }])
		}

		return items
	}

	// MARK: - Uploads

	/// Whether the user may put files into the folder that is shown.
	var canUpload: Bool {
		files.canUpload(to: files.kind(of: files.folder))
	}

	var canCreateFolder: Bool {
		files.canCreateFolders(in: files.kind(of: files.folder))
	}

	func chooseUploads() {
		UploadChooser.shared.ask(for: .data, of: session)
	}

	/// The dialogs of these systems show either files or folders.
	func chooseUploadedFolder() {
		UploadChooser.shared.ask(for: .folder, of: session)
	}
}

/// What a dialog asks for that belongs to the window. The user may show another folder until it is answered.
@MainActor @Observable
final class UploadChooser {
	static let shared = UploadChooser()

	var isShown = false
	private(set) var type = UTType.data
	@ObservationIgnored private weak var session: Session?
	@ObservationIgnored private var folder = RemotePath.root

	fileprivate func ask(for type: UTType, of session: Session) {
		self.type = type
		self.session = session
		folder = session.files.folder
		isShown = true
	}

	fileprivate func upload(_ urls: [URL]) {
		for url in urls.sorted(by: { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }) {
			session?.transfers.upload(url, to: folder)
		}
	}
}

struct UploadDialog: ViewModifier {
	@Bindable private var chooser = UploadChooser.shared

	func body(content: Content) -> some View {
		content
			// Behind the content, as the label would be that of all dialogs in it.
			.background {
				Color.clear
					.fileImporter(isPresented: $chooser.isShown, allowedContentTypes: [chooser.type], allowsMultipleSelection: true) { result in
						if case .success(let urls) = result {
							chooser.upload(urls)
						}
					}
					.fileDialogConfirmationLabel("Upload")
			}
	}
}
