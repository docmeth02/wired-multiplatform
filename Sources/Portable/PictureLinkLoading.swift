import Foundation

/// See Files/PictureLinkLoading.swift. Here a session has no `bytes`, and doesn't ask a delegate with `async` functions.
extension PictureLink {
	/// Loads what is there, which can be anything. The host is the one that has sent it, after all redirections.
	func content(maximumBytes: Int, with configuration: URLSessionConfiguration) async throws -> (data: Data, host: String?) {
		let loader = Loader(maximumBytes: maximumBytes)
		let session = URLSession(configuration: configuration, delegate: loader, delegateQueue: nil)

		defer { session.invalidateAndCancel() }

		let task = session.dataTask(with: address)

		return try await withTaskCancellationHandler {
			try await withCheckedThrowingContinuation { continuation in
				loader.begin(continuation)
				task.resume()
			}
		} onCancel: {
			task.cancel()
		}
	}

	/// The connection stays encrypted, and nobody is told who the user is. The session calls it on one queue, after the task has begun.
	private final class Loader: NSObject, URLSessionDataDelegate, @unchecked Sendable {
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
			if (response as? HTTPURLResponse)?.statusCode != 200 {
				problem = .gone
			} else if response.expectedContentLength > maximumBytes {
				problem = .tooLarge(maximumBytes)
			}

			completionHandler(problem == nil ? .allow : .cancel)
		}

		func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
			guard problem == nil else { return }

			if content.count + data.count > maximumBytes {
				problem = .tooLarge(maximumBytes)
				dataTask.cancel()
			} else {
				content.append(data)
			}
		}

		func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
			// Not every canceled task tells of an error, and a refused redirection leaves the answer that asked for it.
			let failure: (any Error)? = problem ?? error ?? ((task.response as? HTTPURLResponse)?.statusCode == 200 ? nil : PictureError.gone)

			end(failure.map { .failure($0) } ?? .success((content, task.response?.url?.encodedHost)))
		}
	}
}
