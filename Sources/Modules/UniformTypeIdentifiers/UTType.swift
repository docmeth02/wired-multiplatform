/// Linux has this in the shared MIME database, which a port would read.
public struct UTType: Sendable {
	public static let data = UTType()

	public var localizedDescription: String?

	public init?(filenameExtension: String, conformingTo type: UTType) { nil }
	private init() {}
}
