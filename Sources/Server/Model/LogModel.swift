import Foundation
import Observation

/// The end of the log of the server, which grows as the server writes it. The one of the Mac app is a text of AppKit.
@MainActor @Observable
final class LogModel {
	struct Line: Identifiable, Equatable {
		let id: Int
		let text: String
	}

	private static let interval = 0.5
	private static let initialBytes: UInt64 = 64 * 1024
	private static let maximumCount = 5000

	private(set) var lines: [Line] = []

	@ObservationIgnored private var path = ""
	@ObservationIgnored private var position: UInt64 = 0
	@ObservationIgnored private var identity: String?
	/// Bytes of a line that is not complete yet.
	@ObservationIgnored private var buffer = Data()
	@ObservationIgnored private var nextID = 0
	@ObservationIgnored private var timer: Timer?

	func start() {
		open()

		timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { [weak self] _ in
			MainActor.assumeIsolated { self?.read() }
		}
	}

	func stop() {
		timer?.invalidate()
	}

	/// Shows the file that the settings name.
	func open() {
		path = WCSettings.shared().logFile()
		lines = []
		identity = nil
		append([String(localized: "===== Displaying \(path) =====")])
		read()
	}

	/// The file is only open while it is read, so that the server can replace it.
	func read() {
		guard let file = FileHandle(forReadingAtPath: path) else { return }

		defer { try? file.close() }

		// The server creates the file, and rewrites it when its length is limited.
		guard let size = try? file.seekToEnd() else { return }

		let identity = StoredFile.identity(of: file.fileDescriptor)

		if identity != self.identity || size < position {
			self.identity = identity
			buffer = Data()
			position = size <= Self.initialBytes ? 0 : beginning(of: file, size: size)
		}

		guard size > position, (try? file.seek(toOffset: position)) != nil, let data = try? file.readToEnd() else { return }

		position += UInt64(data.count)
		buffer.append(data)

		guard let newline = buffer.lastIndex(of: UInt8(ascii: "\n")) else { return }

		let text = String(decoding: buffer[..<newline], as: UTF8.self)

		buffer = Data(buffer[buffer.index(after: newline)...])
		append(text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init))
	}

	/// That of a whole line.
	private func beginning(of file: FileHandle, size: UInt64) -> UInt64 {
		let start = size - Self.initialBytes

		guard (try? file.seek(toOffset: start)) != nil, let data = try? file.readToEnd(), let newline = data.firstIndex(of: UInt8(ascii: "\n")) else {
			return start
		}

		return start + UInt64(newline - data.startIndex) + 1
	}

	private func append(_ new: [String]) {
		for text in new {
			lines.append(Line(id: nextID, text: text))
			nextID += 1
		}

		lines.removeFirst(max(lines.count - Self.maximumCount, 0))
	}
}
