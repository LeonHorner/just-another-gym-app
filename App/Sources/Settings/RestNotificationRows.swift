import AVFoundation
import SwiftUI

/// Settings rows for the notification at the end of a rest: on or off, its sound, and a hint when iOS blocks it.
struct RestNotificationRows: View {
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    /// Whether the app already explained the notification at the start of a rest.
    let hasExplained: Bool
    var scheduler: any RestNotificationScheduling = LiveRestNotificationScheduler()

    @State private var obstacle: RestNotificationObstacle?
    @State private var previewPlayer: AVAudioPlayer?
    @State private var showImporter = false
    @State private var isImporting = false
    @State private var importFailed = false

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
            customSoundButton
            if let obstacle {
                hint(for: obstacle)
            }
        }
    }

    private func soundPicker(selection: Binding<RestNotificationSound>) -> some View {
        Picker(String(appLocalized: "Sound"), selection: selection) {
            ForEach(preferences.restNotification.sounds) { sound in
                Text(title(of: sound)).tag(sound)
            }
        }
        .pickerStyle(.menu)
        // Also when another file replaces the own sound.
        .onChange(of: preferences.restNotification.soundFileName) { _, fileName in
            preview(fileName)
        }
    }

    private func title(of sound: RestNotificationSound) -> String {
        if sound == .custom, let customSound = preferences.restNotification.customSound {
            return customSound.title
        }
        return sound.localizedTitle
    }

    private var customSoundButton: some View {
        Button {
            showImporter = true
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(String(appLocalized: "Choose own sound"))
                    if isImporting {
                        Spacer()
                        ProgressView()
                    }
                }
                Text(String(appLocalized: "An audio file, of which up to 30 seconds are played"))
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
            }
        }
        .disabled(isImporting)
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.audio]) { result in
            importSound(result)
        }
        .alert(String(appLocalized: "Sound not changed"), isPresented: $importFailed) {
            Button(String(appLocalized: "OK"), role: .cancel) {}
        } message: {
            Text(
                String(
                    appLocalized:
                        "This file cannot be used as a sound. Choose an audio file, for example MP3, M4A or WAV."
                )
            )
        }
    }

    private func importSound(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else {
            importFailed = true
            return
        }
        isImporting = true
        Task {
            defer { isImporting = false }
            do {
                let sound = try await Task.detached { try CustomRestSound.importing(url) }.value
                var settings = preferences.restNotification
                settings.customSound = sound
                settings.sound = .custom
                preferences.restNotification = settings
            } catch {
                importFailed = true
            }
        }
    }

    /// Plays a sound file once. iOS offers no way to play its default notification sound.
    private func preview(_ fileName: String?) {
        previewPlayer?.stop()
        previewPlayer = nil
        guard let fileName else { return }
        let url =
            Bundle.main.url(forResource: fileName, withExtension: nil)
            ?? CustomRestSound.directory.appending(path: fileName)
        // Music from other apps keeps playing, and the silent mode is respected.
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        previewPlayer = try? AVAudioPlayer(contentsOf: url)
        previewPlayer?.play()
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
