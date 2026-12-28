import Synchronization

/// The lock of Apple's module, as far as Wired Client uses it.
public final class OSAllocatedUnfairLock<State>: @unchecked Sendable {
	private let mutex = Mutex<Void>(())
	private nonisolated(unsafe) var state: State

	public init(initialState: State) where State: Sendable {
		state = initialState
	}

	public init(uncheckedState: State) {
		state = uncheckedState
	}

	public func withLock<Result: Sendable>(_ body: @Sendable (inout State) throws -> Result) rethrows -> Result {
		try withLockUnchecked(body)
	}

	public func withLockUnchecked<Result>(_ body: (inout State) throws -> Result) rethrows -> Result {
		mutex._unsafeLock()
		defer { mutex._unsafeUnlock() }

		return try body(&state)
	}
}
