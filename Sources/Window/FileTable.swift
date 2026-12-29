import SwiftUI

/// The counterpart of Views/FileTable.swift, a list with a row of titles above it.
struct FileTable: View {
	/// The folder that takes new files.
	struct Folder: Equatable {
		var path: String
		var kind: RemoteFile.Kind
	}

	struct Version: Equatable {
		var listing: UUID?
		/// What decides which of the files are shown.
		var kind = FileSearch.Kind.any
	}

	fileprivate static let spacing = 10.0
	private static let margin = 14.0
	#if os(Windows)
	/// The list adds the rest.
	private static let rowMargin = margin - 4
	#else
	private static let rowMargin = margin
	#endif

	let files: [RemoteFile]
	/// Another one for other files.
	let version: Version
	var columns: [FileOrder.Column] = [.name]
	@Binding var order: FileOrder
	let selection: Set<String>
	let select: (Set<String>) -> Void
	let actions: FileActions
	/// The files that get a mark.
	var newPaths: Set<String> = []
	/// `nil` for the results of a search.
	var folder: Folder?
	/// Called with the direction when an arrow key leads to the next or previous column.
	var moveFocus: ((_ forward: Bool) -> Void)?
	/// Whether the keys belong to this table.
	var hasFocus = false
	var didFocus: () -> Void = {}

	@State private var sorted = SortedFiles()
	@FocusState private var isFocused

	var body: some View {
		let files = sorted.files(files, version: version, order: order)

		GeometryReader { geometry in
			let widths = FileOrder.Column.widths(of: columns, wanted: wantedWidth, room: geometry.size.width - 2 * Self.margin,
				spacing: Self.spacing).mapValues { CGFloat($0) }

			VStack(spacing: 0) {
				if columns.count > 1 {
					titles(widths)
					Divider()
				}

				list(of: files, widths: widths)
			}
		}
	}

	private func list(of files: [RemoteFile], widths: [FileOrder.Column: CGFloat]) -> some View {
		List(selection: Binding(get: { selection }, set: { select($0) })) {
			ForEach(files, id: \.path) { file in
				FileRow(file: file, isNew: newPaths.contains(file.path), columns: columns, widths: widths)
					.tag(file.path)
					.listRowInsets(EdgeInsets(top: 3, leading: Self.rowMargin, bottom: 3, trailing: Self.rowMargin))
					.listRowSeparator(.hidden)
			}
		}
		.listStyle(.plain)
		.contextMenu(forSelectionType: String.self) { paths in
			ActionMenu(sections: actions.menu(for: files.filter { paths.contains($0.path) }, isSearch: folder == nil))
		} primaryAction: { paths in
			if paths.count == 1, let file = files.first(where: { paths.contains($0.path) }) {
				actions.open(file)
			}
		}
		.accessibilityLabel(label)
		.focused($isFocused)
		.onAppear { isFocused = hasFocus }
		.onChange(of: hasFocus) { isFocused = hasFocus || isFocused }
		.onChange(of: isFocused) {
			if isFocused {
				didFocus()
			}
		}
		.onKeyPress(keys: [.leftArrow, .rightArrow]) { press in
			guard let moveFocus, press.modifiers.isEmpty else { return .ignored }

			moveFocus(press.key == .rightArrow)

			return .handled
		}
	}

	private var label: String {
		guard let folder else { return String(localized: "Results") }

		return folder.path == RemotePath.root ? String(localized: "Files") : RemotePath.name(of: folder.path).printableLine
	}

	// MARK: - Titles

	private func titles(_ widths: [FileOrder.Column: CGFloat]) -> some View {
		HStack(spacing: Self.spacing) {
			ForEach(columns.filter { widths[$0] != nil }, id: \.self) { column in
				HStack(spacing: 0) {
					if column == .size {
						Spacer(minLength: 0)
					}

					title(of: column)

					if column != .size {
						Spacer(minLength: 0)
					}
				}
				.frame(width: widths[column])
			}
		}
		.padding(.horizontal, Self.margin)
		.frame(height: 30)
	}

	private func title(of column: FileOrder.Column) -> some View {
		Button {
			order = FileOrder(column: column, isAscending: order.column == column ? !order.isAscending : true)
		} label: {
			HStack(spacing: 4) {
				Text(column.title)
					.font(.callout)
					.fontWeight(order.column == column ? .semibold : .regular)
					.foregroundStyle(.secondary)
					.lineLimit(1)

				if order.column == column {
					Image(systemName: order.isAscending ? "chevron.up" : "chevron.down")
						.font(.system(size: 9, weight: .semibold))
						.foregroundStyle(.secondary)
						.accessibilityLabel(order.isAscending ? "Ascending" : "Descending")
				}
			}
			.contentShape(.rect)
		}
		.buttonStyle(.plain)
	}

	/// The list of files and that of results have widths of their own.
	private func wantedWidth(of column: FileOrder.Column) -> Double {
		actions.model.settings.widths["\(folder == nil ? "search" : "files").\(column.rawValue)"] ?? column.usualWidth
	}
}

/// Keeps the files in their order, because it takes a while to find it for many of them.
@MainActor
private final class SortedFiles {
	private var files: [RemoteFile] = []
	private var version: FileTable.Version?
	private var order: FileOrder?

	func files(_ files: [RemoteFile], version: FileTable.Version, order: FileOrder) -> [RemoteFile] {
		if self.version != version || self.order != order {
			self.files = order.sort(files)
			self.version = version
			self.order = order
		}

		return self.files
	}
}

private struct FileRow: View {
	let file: RemoteFile
	let isNew: Bool
	let columns: [FileOrder.Column]
	let widths: [FileOrder.Column: CGFloat]

	var body: some View {
		HStack(spacing: FileTable.spacing) {
			name

			ForEach(columns.filter { $0 != .name && widths[$0] != nil }, id: \.self) { column in
				Text(column.text(of: file))
					.monospacedDigit()
					.foregroundStyle(.secondary)
					.lineLimit(1)
					.truncationMode(.tail)
					.frame(width: widths[column], alignment: column == .size ? .trailing : .leading)
			}
		}
		.frame(height: 26)
	}

	private var name: some View {
		HStack(spacing: 7) {
			FileIcon(.icon(for: file.kind, path: file.path), size: 20)
			Text(file.name)
				.lineLimit(1)
				.truncationMode(.middle)
				.frame(maxWidth: .infinity, alignment: .leading)

			if isNew {
				Image(systemName: "circle.fill")
					.font(.system(size: 6))
					.foregroundStyle(.tint)
					.help("New since your last visit")
					.accessibilityLabel("New")
			}

			if columns.count == 1, file.isFolder {
				Image(systemName: "chevron.right")
					.font(.system(size: 9, weight: .semibold))
					.foregroundStyle(.tertiary)
					.accessibilityHidden(true)
			}
		}
		.frame(width: widths[.name])
	}
}

private struct ActionMenu: View {
	let sections: [[FileActions.Item]]

	var body: some View {
		ForEach(Array(sections.enumerated()), id: \.offset) { index, section in
			if index > 0 {
				Divider()
			}

			ForEach(section) { item in
				Button(item.title, action: item.perform)
					.disabled(!item.isEnabled)
			}
		}
	}
}

extension FileOrder.Column {
	/// Wide enough for usual values in all languages.
	var minimumWidth: Double {
		switch self {
		case .name, .location: 120
		case .kind: 70
		case .created, .modified: 130
		case .size: 88
		}
	}

	var usualWidth: Double {
		switch self {
		case .name: 200
		case .location: 220
		case .kind: 140
		case .created, .modified: 170
		case .size: 100
		}
	}

	/// The widths of columns that fill the room. The names get what is left. If there is too little of it, the others
	/// shrink, and at last some are left out.
	static func widths(of columns: [Self], wanted: (Self) -> Double, room: Double, spacing: Double) -> [Self: Double] {
		var others = columns.filter { $0 != .name }

		/// What is left when all columns have their minimum.
		func rest() -> Double {
			let minimum = others.map(\.minimumWidth).reduce(Self.name.minimumWidth, +)

			return room - spacing * Double(others.count) - minimum
		}

		// The icon also tells the kind.
		for column in [Self.kind, .created, .modified] where rest() < 0 {
			others.removeAll { $0 == column }
		}

		let rest = max(rest(), 0)
		let extras = others.map { max(wanted($0) - $0.minimumWidth, 0) }
		let extra = extras.reduce(0, +)
		let part = extra > rest ? rest / extra : 1
		var widths = [Self.name: Self.name.minimumWidth + rest - extra * part]

		for (column, extra) in zip(others, extras) {
			widths[column] = column.minimumWidth + extra * part
		}

		return widths
	}

	fileprivate var title: String {
		switch self {
		case .name: String(localized: "Name")
		case .location: String(localized: "Where")
		case .kind: String(localized: "Kind")
		case .created: String(localized: "Created")
		case .modified: String(localized: "Modified")
		case .size: String(localized: "Size")
		}
	}

	fileprivate func text(of file: RemoteFile) -> String {
		switch self {
		case .name: file.name
		case .location: RemotePath.location(of: file.path)
		case .kind: file.kindDescription
		case .created: file.created?.relativeDescription ?? ""
		case .modified: file.modified?.relativeDescription ?? ""
		case .size: file.sizeDescription
		}
	}
}

extension RemotePath {
	/// The folder of a file as it is shown, "Audio › Field Recordings". It is empty for the root.
	static func location(of path: String) -> String {
		parent(of: path).split(separator: "/").map { String($0).printableLine }.joined(separator: " › ")
	}
}
