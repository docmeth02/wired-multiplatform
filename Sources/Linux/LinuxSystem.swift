import Foundation
import Glibc

/// The names that the shared sources use for functions of the C library.
enum Darwin {
	static func open(_ path: String, _ flags: Int32, _ mode: mode_t) -> Int32 { Glibc.open(path, flags, mode) }
	static func read(_ descriptor: Int32, _ buffer: UnsafeMutableRawPointer?, _ count: Int) -> Int { Glibc.read(descriptor, buffer!, count) }
	static func write(_ descriptor: Int32, _ buffer: UnsafeRawPointer?, _ count: Int) -> Int { Glibc.write(descriptor, buffer!, count) }
	static func close(_ descriptor: Int32) -> Int32 { Glibc.close(descriptor) }
	static func poll(_ descriptors: UnsafeMutablePointer<pollfd>, _ count: Int, _ timeout: Int32) -> Int32 {
		Glibc.poll(descriptors, nfds_t(count), timeout)
	}
}

let RENAME_EXCL = 1

/// Fails if there is something with the new name.
func renamex_np(_ from: String, _ to: String, _ flags: UInt32) -> Int32 {
	// Glibc has renameat2, but its module for Swift doesn't show it. A link fails in the same way if the name is taken.
	guard link(from, to) == 0 else { return -1 }

	return unlink(from)
}

/// Refuses links only at the end of the path.
let O_NOFOLLOW_ANY = O_NOFOLLOW

let kLSQuarantineAgentNameKey = "", kLSQuarantineTypeKey = "", kLSQuarantineTypeOtherDownload = ""

extension URLResourceValues {
	/// Linux asks nobody before it opens a download, but a new file can't be run either.
	var quarantineProperties: [String: Any]? {
		get { nil }
		set {}
	}
}

/// There are no resource forks.
let XATTR_RESOURCEFORK_NAME = ""
func getxattr(_ path: String, _ name: String, _ value: UnsafeMutableRawPointer?, _ size: Int, _ position: UInt32, _ options: Int32) -> Int { -1 }

struct NSSound {
	init?(named name: String) { nil }
	func play() {}
	static func beep() {}
}

final class NSHashTable<Object: AnyObject> {
	private struct Reference { weak var object: Object? }
	private var references: [Reference] = []

	static func weakObjects() -> NSHashTable { NSHashTable() }

	var allObjects: [Object] { references.compactMap(\.object) }

	func add(_ object: Object?) {
		remove(object)
		references.append(Reference(object: object))
	}

	func remove(_ object: Object?) {
		references.removeAll { $0.object == nil || $0.object === object }
	}
}

extension URL {
	static var cachesDirectory: URL { FileManager.default.homeDirectoryForCurrentUser.appending(path: ".cache") }
	static var downloadsDirectory: URL { FileManager.default.homeDirectoryForCurrentUser.appending(path: "Downloads") }
}

#if !WIRED_WINDOW
/// SwiftUI has this for lists.
extension Array {
	mutating func move(fromOffsets source: IndexSet, toOffset destination: Int) {
		let moved = source.map { self[$0] }
		let target = destination - source.count { $0 < destination }

		for index in source.reversed() { remove(at: index) }

		insert(contentsOf: moved, at: target)
	}
}
#endif

#if !WIRED_WINDOW
struct LocalizedStandardComparator: SortComparator, Codable, Hashable {
	var order = SortOrder.forward

	func compare(_ left: String, _ right: String) -> ComparisonResult {
		let result = left.compare(right, options: [.caseInsensitive, .numeric, .diacriticInsensitive])

		return order == .forward ? result : ComparisonResult(rawValue: -result.rawValue)!
	}
}

extension SortComparator where Self == LocalizedStandardComparator {
	static var localizedStandard: Self { Self() }
}
#endif

extension DateFormatter {
	/// Foundation has the type of this but not the property. The names of days may be written in the wrong case.
	var formattingContext: Context {
		get { .unknown }
		set {}
	}
}
