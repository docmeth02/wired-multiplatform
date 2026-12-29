import SwiftUI

/// The log of the server, which follows its end.
struct LogView: View {
	let log: LogModel

	var body: some View {
		ScrollView {
			LazyVStack(alignment: .leading, spacing: 1) {
				ForEach(log.lines) { line in
					Text(verbatim: line.text)
						.font(.callout.monospaced())
						.textSelection(.enabled)
						.frame(maxWidth: .infinity, alignment: .leading)
				}
			}
			.padding(12)
		}
		.defaultScrollAnchor(.bottom, for: .initialOffset)
		.defaultScrollAnchor(.bottom, for: .sizeChanges)
		.accessibilityLabel("Log")
		.toolbar {
			Button("Copy", systemImage: "doc.on.doc") {
				NSPasteboard.general.clearContents()
				NSPasteboard.general.setString(log.lines.map(\.text).joined(separator: "\n"), forType: .string)
			}
			.help("Copy")
		}
	}
}
