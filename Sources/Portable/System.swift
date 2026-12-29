import Foundation
#if WIRED_WINDOW
import SwiftUI
#endif

let kLSQuarantineAgentNameKey = "agent", kLSQuarantineTypeKey = "type", kLSQuarantineTypeOtherDownload = "download"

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

#if WIRED_WINDOW
/// For files that only import AppKit.
typealias NSSound = SwiftUI.NSSound
#else
struct NSSound {
	init?(named name: String) { nil }
	func play() {}
	static func beep() {}
}
#endif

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
