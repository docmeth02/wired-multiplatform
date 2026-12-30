import SwiftUI

/// The counterpart of Views/AnimatedPicture.swift: shows the frames of a picture above its still image, as long as it is in view.
struct AnimatedPicture: View {
	/// More animations don't move at the same time.
	private static let maximumMovingCount = 8
	/// So many frames in a row can need more time than they are shown. One of them can be slow because of something else.
	private static let maximumLateCount = 5
	/// Each frame goes to the system as a picture of its own, for which this is enough.
	private static let shortestDuration = Duration.milliseconds(40)
	/// How often one that has no place yet looks for one.
	private static let pause = Duration.milliseconds(300)

	@MainActor private static var movingCount = 0

	let picture: ShownPicture
	@Binding var playback: PicturePlayback
	let motion: PictureOptions.Motion
	var maximumSide = PictureDecoder.usualSide

	@State private var frames: PictureFrames?
	@State private var image: CGImage?
	/// The next frame.
	@State private var index = 0
	@State private var isInView = true

	var body: some View {
		Group {
			if let image {
				Image(decorative: image, scale: 1)
					.resizable()
					.scaledToFit()
			} else {
				Color.clear
			}
		}
		.allowsHitTesting(false)
		.accessibilityHidden(true)
		// Outside of a scroll view it always is.
		.onGeometryChange(for: Bool.self) { $0.bounds(of: .scrollView)?.intersects(CGRect(origin: .zero, size: $0.size)) ?? true } action: { isInView = $0 }
		.task(id: isInView && playback.isPlaying(motion)) {
			if isInView, playback.isPlaying(motion) {
				await play()
			}
		}
	}

	private func play() async {
		while Self.movingCount >= Self.maximumMovingCount {
			guard (try? await Task.sleep(for: Self.pause)) != nil else { return }
		}

		Self.movingCount += 1
		defer { Self.movingCount -= 1 }

		let frames = frames ?? PictureFrames(picture.file, maximumSide: maximumSide)
		var lateCount = 0

		self.frames = frames

		while !Task.isCancelled {
			let start = ContinuousClock.now

			// The still image stays if the file is damaged.
			guard let frame = await frames.frame(index), !Task.isCancelled else { return }

			lateCount = frame.decodingTime > max(frame.duration, Self.shortestDuration) ? lateCount + 1 : 0

			guard lateCount < Self.maximumLateCount else {
				(image, index) = (nil, 0)

				return playback.stop(motion)
			}

			let isLast = index + 1 == picture.file.frameCount

			image = frame.image
			index = (index + 1) % picture.file.frameCount
			try? await Task.sleep(until: start + max(frame.duration, Self.shortestDuration), clock: .continuous)

			if isLast, !Task.isCancelled, !playback.repeats(motion) {
				playback.hasEnded = true

				return
			}
		}
	}
}
