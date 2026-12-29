import SwiftUI

/// Settings rows for the notification at the end of a rest: on or off, its sound, and a hint when iOS blocks it.
struct RestNotificationRows: View {
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    /// Whether the app already explained the notification at the start of a rest.
    let hasExplained: Bool
    var scheduler: any RestNotificationScheduling = LiveRestNotificationScheduler()

    @State private var obstacle: RestNotificationObstacle?

    var body: some View {
        @Bindable var preferences = preferences
        Toggle(isOn: $preferences.restNotification.isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(appLocalized: "Rest notification"))
                Text(String(appLocalized: "Tells you when a rest ends while the app is not open"))
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
            }
        }
        // Also runs after coming back from the settings of the iPhone.
        .task(id: scenePhase) { await updateObstacle() }

        if preferences.restNotification.isOn {
            soundPicker(selection: $preferences.restNotification.sound)
            if let obstacle {
                hint(for: obstacle)
            }
        }
    }

    private func soundPicker(selection: Binding<RestNotificationSound>) -> some View {
        let title = String(appLocalized: "Sound")
        let picker = Picker(title, selection: selection) {
            ForEach(RestNotificationSound.allCases) { sound in
                Text(sound.localizedTitle).tag(sound)
            }
        }
        return VStack(alignment: .leading, spacing: 8) {
            if dynamicTypeSize.isAccessibilitySize {
                picker.pickerStyle(.menu)
            } else {
                // A segmented picker does not show its title.
                Text(title)
                    .accessibilityHidden(true)
                picker.pickerStyle(.segmented)
            }
        }
    }

    private func hint(for obstacle: RestNotificationObstacle) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text(String(appLocalized: "Notifications are not allowed for this app."))
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
            switch obstacle {
            case .denied:
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                    Button(String(appLocalized: "Open iPhone Settings")) { openURL(url) }
                }
            case .notAsked:
                Button(String(appLocalized: "Allow notifications")) {
                    Task {
                        _ = await scheduler.requestAuthorizationIfNeeded()
                        await updateObstacle()
                    }
                }
            }
        }
    }

    private func updateObstacle() async {
        obstacle = await scheduler.obstacle(hasExplained: hasExplained)
    }
}
