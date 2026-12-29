import CFileManager
import Foundation

// In a file of its own, because the header of Windows has other types with names of Foundation.

extension URL {
	/// Opens the folder and selects what is at this path.
	@MainActor
	func showInFileManager() {
		#if os(Windows)
		path.replacing("/", with: "\\").withCString(encodedAs: UTF16.self) { wired_file_manager_show($0) }
		#else
		wired_file_manager_show(path)
		#endif
	}
}
