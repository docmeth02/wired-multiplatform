import SwiftUI

/// The counterpart of Views/LanguageSection.swift. The sandbox of a Flatpak ends with the application, so nothing could start it again.
struct LanguageSection: View {
	let language: AppLanguage

	var body: some View {
		Section {
			Picker("Application Language", selection: Binding { language.selection } set: { language.select($0) }) {
				Text("System").tag(String?.none)

				ForEach(language.languages, id: \.self) {
					Text(verbatim: AppLanguage.name(of: $0)).tag(String?.some($0))
				}
			}
			.accessibilityLabel("Application Language")
		} footer: {
			if language.needsRestart {
				SettingsNote("The language changes when the application starts again.")
			}
		}
	}
}
