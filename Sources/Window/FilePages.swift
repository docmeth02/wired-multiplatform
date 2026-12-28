import SwiftUI

/// The counterpart of Views/FilesView.swift. It only lists the files of the first folder yet.
struct FilesView: View {
	let model: AppModel
	let session: Session
	@State private var selection: Set<String> = []

	private var files: [RemoteFile] { model.settings.fileOrder.sort(session.files.listings[session.files.folder]?.files ?? []) }

	var body: some View {
		Table(files, selection: $selection) {
			TableColumn("Name") { file in Label(file.name, systemImage: file.isFolder ? "folder" : "doc") }
			TableColumn("Size") { file in Text(file.sizeDescription) }
			TableColumn("Kind") { file in Text(file.kindDescription) }
		}
		.task { session.files.loadIfNeeded() }
	}
}

extension RemoteFile: Identifiable {
	var id: String { path }
}

/// The pages for transfers come after the first preview.
struct SearchView: View {
	let model: AppModel
	let session: Session
	let search: FileSearch

	var body: some View { ContentUnavailableView("Search", systemImage: "magnifyingglass") }
}

struct TransfersView: View {
	let model: AppModel
	let session: Session

	var body: some View { ContentUnavailableView("Transfers", systemImage: "arrow.up.arrow.down") }
}

extension Transfers {
	var queuedCount: Int {
		transfers.count { transfer in
			if case .queuedByServer = transfer.state { true } else { transfer.state == .queued }
		}
	}

	/// The one that says most about what is going on.
	var currentTransfer: Transfer? {
		transfers.first { $0.state == .running } ?? transfers.first(where: \.isActive)
	}
}

struct TransferStrip: View {
	let transfer: Transfer
	let queuedCount: Int
	let show: () -> Void

	var body: some View { EmptyView() }
}

struct NewFolderView: View {
	let session: Session
	let folder: String

	var body: some View { EmptyView() }
}
