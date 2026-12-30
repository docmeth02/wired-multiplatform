import SwiftUI

/// The counterpart of Views/EventSettings.swift, with the sounds of this system. What is said there about the Dock is about the
/// taskbar here.
struct EventSettings: View {
	/// The names get all the room that the columns beside them leave, on both systems.
	private static let choiceWidth: CGFloat = 72
	private static let soundWidth: CGFloat = 150
	private static let spacing: CGFloat = 8

	@Bindable var settings: Settings

	@Environment(\.scenePhase) private var scenePhase
	@State private var sounds = Sounds.all(with: Sounds.own)

	var body: some View {
		Form {
			Section {
				VStack(alignment: .leading, spacing: 7) {
					HStack(spacing: Self.spacing) {
						Text("Event")
							.frame(maxWidth: .infinity, alignment: .leading)
						heading("Notify")
						heading("Taskbar")
							.help("Ask for attention in the taskbar")
						heading("Chat")
							.help("Show it in the chat")
						heading("Sound", width: Self.soundWidth)
					}
					.font(.callout)
					.foregroundStyle(.secondary)
					.accessibilityHidden(true)

					ForEach(EventKind.allCases, id: \.self) { event in
						Divider()
						row(event)
					}
				}
				.toggleStyle(.checkbox)
			} footer: {
				SettingsNote("There is no notification for what you are looking at.")
			}

			Section {
				HStack(spacing: Self.spacing) {
					Text(Self.ownSoundsNote)
						.frame(maxWidth: .infinity, alignment: .leading)
					Button("Show Sounds Folder") { Sounds.showOwnFolder() }
						.fixedSize()
				}
			}

			Section {
				SettingsToggle("Show new messages and broadcasts at once", isOn: $settings.opensMessages)
			}
		}
		// The user comes back from the folder.
		.onChange(of: scenePhase) { sounds = Sounds.all(with: Sounds.own) }
	}

	#if os(Windows)
	private static let ownSoundsNote: LocalizedStringKey = "Put WAV files into the sounds folder to use them here."
	#else
	private static let ownSoundsNote: LocalizedStringKey = "Put sound files into the sounds folder to use them here."
	#endif

	private func heading(_ title: LocalizedStringKey, width: CGFloat = Self.choiceWidth) -> some View {
		Text(title)
			.lineLimit(1)
			.frame(width: width, alignment: .leading)
	}

	private func row(_ event: EventKind) -> some View {
		HStack(spacing: Self.spacing) {
			Text(event.title)
				.frame(maxWidth: .infinity, alignment: .leading)
			choice("\(event.title): notify", isOn: $settings[event].notifies)
			choice("\(event.title): ask for attention in the taskbar", isOn: $settings[event].bouncesInDock)

			if event.canBeShownInChat {
				choice("\(event.title): show in the chat", isOn: $settings[event].isShownInChat)
			} else {
				Color.clear
					.frame(width: Self.choiceWidth, height: 1)
			}

			Picker("\(event.title): sound", selection: sound(of: event)) {
				Text("No Sound").tag(String?.none)

				ForEach(sounds) { sound in
					Text(sound.title).tag(Optional(sound.id))
				}

				// One that is not there any more, so that the settings don't say "No Sound".
				if let name = settings[event].sound, Sounds.sound(named: name, in: sounds) == nil {
					Text(name).tag(Optional(name))
				}
			}
			.frame(width: Self.soundWidth, alignment: .leading)
		}
		.labelsHidden()
	}

	private func choice(_ title: LocalizedStringKey, isOn: Binding<Bool>) -> some View {
		Toggle(title, isOn: isOn)
			.frame(width: Self.choiceWidth, alignment: .leading)
	}

	/// Lets the user hear the sound that was chosen.
	private func sound(of event: EventKind) -> Binding<String?> {
		Binding(get: { settings[event].sound.map { Sounds.sound(named: $0, in: sounds)?.id ?? $0 } }, set: { name in
			settings[event].sound = name
			name.flatMap { NSSound(named: $0) }?.play()
		})
	}
}
