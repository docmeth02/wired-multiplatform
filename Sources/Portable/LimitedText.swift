extension String {
	/// Shortens what was inserted into the text before, so that nothing else gets lost.
	func limited(to limit: Int, after old: String) -> String {
		guard count > limit else { return self }

		let start = commonPrefix(with: old)
		let end = String(String(dropFirst(start.count).reversed()).commonPrefix(with: String(old.dropFirst(start.count).reversed())).reversed())
		let room = limit - start.count - end.count

		guard room >= 0 else { return String(prefix(limit)) }

		return start + dropFirst(start.count).prefix(room) + end
	}

	private func commonPrefix(with other: String) -> String {
		String(zip(self, other).prefix { $0 == $1 }.map(\.0))
	}
}
