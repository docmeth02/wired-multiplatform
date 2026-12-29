import SwiftUI

/// See Views/ClosingObserver.swift of the Mac app. Here the views disappear when their window closes, which has the same effect.
struct ClosingObserver: View {
	let action: () -> Void

	var body: some View { EmptyView() }
}
