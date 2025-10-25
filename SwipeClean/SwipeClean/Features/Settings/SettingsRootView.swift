import SwiftUI

struct SettingsRootView: View {
    @ObservedObject private var environment: AppEnvironment

    init(environment: AppEnvironment) {
        _environment = ObservedObject(wrappedValue: environment)
    }

    var body: some View {
        NavigationView {
            Form {
                Section(String(localized: "settings_playback_section")) {
                    Toggle(isOn: Binding(get: {
                        environment.preferences.includeScreenshots
                    }, set: { newValue in
                        Task { await environment.updatePreferences { $0.includeScreenshots = newValue } }
                    })) {
                        Text(String(localized: "settings_include_screenshots"))
                    }

                    Toggle(isOn: Binding(get: {
                        environment.preferences.includeFavoritesInDeck
                    }, set: { newValue in
                        Task { await environment.updatePreferences { $0.includeFavoritesInDeck = newValue } }
                    })) {
                        Text(String(localized: "settings_include_favorites"))
                    }

                    Picker(String(localized: "settings_auto_advance"), selection: Binding(get: {
                        environment.preferences.autoAdvanceSpeed
                    }, set: { newValue in
                        Task { await environment.updatePreferences { $0.autoAdvanceSpeed = newValue } }
                    })) {
                        ForEach(AutoAdvanceSpeed.allCases) { speed in
                            Text(LocalizedStringKey(speed.localizedTitleKey)).tag(speed)
                        }
                    }
                }

                Section(String(localized: "settings_feedback_section")) {
                    Toggle(isOn: Binding(get: {
                        environment.preferences.hapticsEnabled
                    }, set: { newValue in
                        Task { await environment.updatePreferences { $0.hapticsEnabled = newValue } }
                    })) {
                        Text(String(localized: "settings_haptics"))
                    }

                    Toggle(isOn: Binding(get: {
                        environment.preferences.soundEnabled
                    }, set: { newValue in
                        Task { await environment.updatePreferences { $0.soundEnabled = newValue } }
                    })) {
                        Text(String(localized: "settings_sounds"))
                    }
                }

                Section(String(localized: "settings_helpers_section")) {
                    Toggle(isOn: Binding(get: {
                        environment.preferences.duplicatesModeEnabled
                    }, set: { newValue in
                        Task { await environment.toggleDuplicatesMode(enabled: newValue) }
                    })) {
                        Text(String(localized: "settings_duplicates_mode"))
                    }
                    .tint(.orange)

                    Toggle(isOn: Binding(get: {
                        environment.preferences.bigFilesHelperEnabled
                    }, set: { newValue in
                        Task { await environment.updatePreferences { $0.bigFilesHelperEnabled = newValue } }
                    })) {
                        Text(String(localized: "settings_big_files_helper"))
                    }

                    Text(String(localized: "settings_free_note"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section(String(localized: "settings_about_section")) {
#if DEBUG
                    NavigationLink(String(localized: "settings_debug_panel")) {
                        DebugPanelRootView(environment: environment)
                    }
#endif
                    Text(String(format: String(localized: "settings_version_format"), AppInfo.versionString))
                        .foregroundStyle(.secondary)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .navigationTitle(String(localized: "settings_title"))
        }
    }
}
