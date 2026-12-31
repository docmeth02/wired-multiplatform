import CryptoKit
import Foundation

/// The counterpart of Model/FileCopier.swift of the Mac app: copies files and finds out their checksums, tells how far it is, and
/// stops when it is cancelled. It never follows a link and never replaces anything.
struct FileCopier: Sendable {
	struct Contents: Equatable, Sendable {
		var size: UInt64 = 0
		var checksum = ""
	}

	/// In bytes.
	let progress: Progress

	private static let chunkSize = 1 << 20

	/// Only what this user can read, and nobody else.
	func copyPrivately(_ path: String, to newPath: String) throws -> Contents {
		try copy(path, to: newPath, withAttributes: false)
	}

	/// With its date and permissions.
	func copyWithAttributes(_ path: String, to newPath: String) throws -> Contents {
		try copy(path, to: newPath, withAttributes: true)
	}

	private func copy(_ path: String, to newPath: String, withAttributes: Bool) throws -> Contents {
		let source = try open(path)

		defer { FileCalls.close(source.descriptor) }

		let target = withAttributes ? FileCalls.createLikeOthers(newPath) : FileCalls.create(newPath)

		guard target >= 0 else { throw FileError.unwritable(newPath, errno) }

		defer { FileCalls.close(target) }

		let contents = try read(source.descriptor, at: path) { try Self.write($0, to: target, at: newPath) }

		if withAttributes { FileCalls.setAttributes(of: target, like: source.descriptor, source.status) }

		guard FileCalls.synchronize(target) else { throw FileError.unwritable(newPath, errno) }

		return contents
	}

	/// Those of a folder, after everything is in it.
	func copyAttributes(ofFolder path: String, to newPath: String) throws {
		guard let status = FileCalls.status(of: path, followsLinks: false) else { throw FileError.unreadable(path, errno) }

		guard status.kind == .folder else { throw FileError.unreadable(path, ENOTDIR) }

		FileCalls.setAttributes(ofFolder: newPath, like: path, status)
		// The names in it, also if the old folder is gone. Not every volume can do this for a folder.
		_ = FileCalls.synchronize(newPath)
	}

	/// What a file contains, without copying it.
	func contents(of path: String) throws -> Contents {
		let source = try open(path)

		defer { FileCalls.close(source.descriptor) }

		return try read(source.descriptor, at: path) { _ in }
	}

	/// A small file, which can't be another one afterwards.
	func data(of path: String) throws -> (data: Data, contents: Contents) {
		let source = try open(path)
		var data = Data()

		defer { FileCalls.close(source.descriptor) }

		let contents = try read(source.descriptor, at: path) { data.append(contentsOf: $0) }

		return (data, contents)
	}

	/// The path must be a real one, as a link anywhere in it is refused: somebody could have put it there since it was checked.
	private func open(_ path: String) throws -> (descriptor: Int32, status: FileCalls.Status) {
		let descriptor = FileCalls.openForReading(path)

		guard descriptor >= 0 else { throw FileError.unreadable(path, errno) }

		guard let status = FileCalls.status(of: descriptor), status.kind == .file, FileCalls.path(of: descriptor, isAt: path) else {
			FileCalls.close(descriptor)

			throw FileError.unreadable(path, EINVAL)
		}

		return (descriptor, status)
	}

	static func write(_ bytes: UnsafeRawBufferPointer, to target: Int32, at path: String) throws {
		var rest = bytes[...]

		while !rest.isEmpty {
			let count = FileCalls.write(target, UnsafeRawBufferPointer(rebasing: rest))

			guard count > 0 || errno == EINTR else { throw FileError.unwritable(path, errno) }

			rest = rest.dropFirst(max(count, 0))
		}
	}

	private func read(_ source: Int32, at path: String, _ use: (UnsafeRawBufferPointer) throws -> Void) throws -> Contents {
		let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: Self.chunkSize, alignment: 16)
		var hash = SHA256(), size: UInt64 = 0

		defer { buffer.deallocate() }

		while true {
			if progress.isCancelled { throw CancellationError() }

			let count = FileCalls.read(source, buffer)

			if count < 0, errno == EINTR { continue }

			guard count >= 0 else { throw FileError.unreadable(path, errno) }

			if count == 0 { break }

			let bytes = UnsafeRawBufferPointer(rebasing: buffer[..<count])

			hash.update(bufferPointer: bytes)
			try use(bytes)
			size += UInt64(count)
			progress.completedUnitCount += Int64(count)
		}

		return Contents(size: size, checksum: hash.finalize().map { String(format: "%02x", $0) }.joined())
	}
}
