import SwiftUI

/// The counterpart of Views/EventSettings.swift, which looks for the sounds in the folders of macOS. What is said there
/// about the Dock is about the taskbar here.
struct EventSettings: View {
	/// TepUI plays a sound of the system for these names of macOS, so the settings are the same everywhere.
	private static let sounds = ["Basso", "Blow", "Bottle", "Frog", "Funk", "Glass", "Hero", "Morse", "Ping", "Pop", "Purr", "Sosumi", "Submarine", "Tink"]

	/// The names get all the room that the columns beside them leave, on both systems.
	private static let choiceWidth: CGFloat = 72
	private static let soundWidth: CGFloat = 130
	private static let spacing: CGFloat = 8

	@Bindable var settings: Settings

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
				SettingsToggle("Show new messages and broadcasts at once", isOn: $settings.opensMessages)
			}
		}
	}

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

				ForEach(names(with: settings[event].sound), id: \.self) { name in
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
		Binding(get: { settings[event].sound }, set: { name in
			settings[event].sound = name
			name.flatMap { NSSound(named: $0) }?.play()
		})
	}

	private func names(with name: String?) -> [String] {
		Self.sounds + [name].compactMap { $0 }.filter { !Self.sounds.contains($0) }
	}
}
