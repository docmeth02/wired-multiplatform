import CFileManager
import Foundation
import os
import UniformTypeIdentifiers

extension UTType {
	private static let maximumLength = 16
	private static let maximumCount = 1000
	private static let known = OSAllocatedUnfairLock(initialState: [String: String?]())

	/// What the system calls files of this type. This replaces the property of TepUI, which only knows the names of apps.
	var localizedDescription: String? {
		guard let type = preferredFilenameExtension, type.count <= Self.maximumLength,
			type.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }

		if let known = Self.known.withLock({ $0[type] }) {
			return known
		}

		let name = Self.name(ofFile: "file." + type)

		Self.known.withLock { known in
			// The types come from servers.
			if known.count < Self.maximumCount {
				known[type] = .some(name)
			}
		}

		return name
	}

	#if os(Windows)
	private static func name(ofFile file: String) -> String? {
		var kind = [WCHAR](repeating: 0, count: 80)

		guard wired_file_kind(Array(file.utf16) + [0], &kind) != 0 else { return nil }

		return String(decoding: kind.prefix { $0 != 0 }, as: UTF16.self)
	}
	#else
	private static func name(ofFile file: String) -> String? {
		guard let kind = wired_file_kind(file) else { return nil }
		defer { g_free(kind) }

		return String(cString: kind)
	}
	#endif
}
