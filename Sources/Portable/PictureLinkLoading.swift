import Foundation

/// See Files/PictureLinkLoading.swift. Here a session has no `bytes`, and doesn't ask a delegate with `async` functions.
extension PictureLink {
	/// Loads what is there, which can be anything. The host is the one that has sent it, after all redirections.
	func content(maximumBytes: Int, with configuration: URLSessionConfiguration) async throws -> (data: Data, host: String?) {
		let loader = Loader(maximumBytes: maximumBytes)
		let task = Loaders.with(configuration).task(for: address, loader: loader)

		return try await withTaskCancellationHandler {
			try await withCheckedThrowingContinuation { continuation in
				loader.begin(continuation)
				task.resume()
			}
		} onCancel: {
			task.cancel()
		}
	}

	/// The connection stays encrypted, and nobody is told who the user is.
	///
	/// The session stays for good. Foundation crashes when a session goes whose connection is still open, as with every address with HTTPS:
	/// https://github.com/swiftlang/swift-corelibs-foundation/issues/5203
	private final class Loaders: NSObject, URLSessionDataDelegate, @unchecked Sendable {
		/// What differs between the configurations. In the app they are all the same.
		private struct Kind: Hashable {
			let protocols: [ObjectIdentifier]
			let timeouts: [TimeInterval]

			init(_ configuration: URLSessionConfiguration) {
				protocols = (configuration.protocolClasses ?? []).map { ObjectIdentifier($0) }
				timeouts = [configuration.timeoutIntervalForRequest, configuration.timeoutIntervalForResource]
			}
		}

		private static let lock = NSLock()
		nonisolated(unsafe) private static var all: [Kind: Loaders] = [:]

		private let lock = NSLock()
		private var loaders: [Int: Loader] = [:]
		private var session: URLSession!

		private init(_ configuration: URLSessionConfiguration) {
			super.init()

			session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
		}

		static func with(_ configuration: URLSessionConfiguration) -> Loaders {
			let kind = Kind(configuration)

			return lock.withLock {
				let found = all[kind] ?? Loaders(configuration)

				all[kind] = found

				return found
			}
		}

		/// It has not begun yet.
		func task(for address: URL, loader: Loader) -> URLSessionTask {
			let task = session.dataTask(with: address)

			lock.withLock { loaders[task.taskIdentifier] = loader }

			return task
		}

		private func loader(of task: URLSessionTask) -> Loader? {
			lock.withLock { loaders[task.taskIdentifier] }
		}

		func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
			completionHandler: @escaping (URLRequest?) -> Void) {
			completionHandler(request.url?.isSafe == true ? request : nil)
		}

		func urlSession(_ session: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge,
			completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
			// Certificates are checked without asking, so this is always about a password.
			completionHandler(.cancelAuthenticationChallenge, nil)
		}

		func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
			completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
			completionHandler(loader(of: dataTask)?.accepts(response) == true ? .allow : .cancel)
		}

		func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
			if loader(of: dataTask)?.takes(data) != true {
				dataTask.cancel()
			}
		}

		func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
			lock.withLock { loaders.removeValue(forKey: task.taskIdentifier) }?.complete(task, error: error)
		}
	}

	/// What one address has sent. The session calls it on one queue, after the task has begun.
	private final class Loader: @unchecked Sendable {
		typealias Outcome = Result<(data: Data, host: String?), any Error>

		private let maximumBytes: Int
		private let lock = NSLock()
		private var continuation: CheckedContinuation<(data: Data, host: String?), any Error>?
		/// There if the task was canceled before anybody waited for it.
		private var outcome: Outcome?
		private var content = Data()
		private var problem: PictureError?

		init(maximumBytes: Int) {
			self.maximumBytes = maximumBytes
		}

		func begin(_ continuation: CheckedContinuation<(data: Data, host: String?), any Error>) {
			let outcome = lock.withLock {
				if outcome == nil {
					self.continuation = continuation
				}

				return outcome
			}

			if let outcome {
				continuation.resume(with: outcome)
			}
		}

		private func end(_ outcome: Outcome) {
			let continuation = lock.withLock {
				defer { continuation = nil }

				if continuation == nil {
					self.outcome = outcome
				}

				return continuation
			}

			continuation?.resume(with: outcome)
		}

		func accepts(_ response: URLResponse) -> Bool {
			if (response as? HTTPURLResponse)?.statusCode != 200 {
				problem = .gone
			} else if response.expectedContentLength > maximumBytes {
				problem = .tooLarge(maximumBytes)
			}

			return problem == nil
		}

		func takes(_ data: Data) -> Bool {
			guard problem == nil else { return false }

			if content.count + data.count > maximumBytes {
				problem = .tooLarge(maximumBytes)
			} else {
				content.append(data)
			}

			return problem == nil
		}

		func complete(_ task: URLSessionTask, error: (any Error)?) {
			// Not every canceled task tells of an error, and a refused redirection leaves the answer that asked for it.
			let failure: (any Error)? = problem ?? error ?? ((task.response as? HTTPURLResponse)?.statusCode == 200 ? nil : PictureError.gone)

			end(failure.map { .failure($0) } ?? .success((content, task.response?.url?.encodedHost)))
		}
	}
}
