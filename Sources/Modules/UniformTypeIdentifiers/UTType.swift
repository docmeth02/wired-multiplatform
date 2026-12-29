/// As much of a file's type as the core needs, which is built without TepUI.
public struct UTType: Sendable {
	public static let data = UTType(filenameExtension: "", conformingTo: nil)!

	public let preferredFilenameExtension: String?

	public init?(filenameExtension: String, conformingTo type: UTType?) {
		preferredFilenameExtension = filenameExtension.isEmpty ? nil : filenameExtension
	}
}
