import GymCore
import SwiftUI

/// Creates a backup with photos and videos and hands it to the share sheet, which can also save it to a file.
struct MediaBackupSheet: View {
    private struct CreatedBackup: Identifiable {
        let id = UUID()
        let url: URL
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(GymStore.self) private var store
    @Environment(AppPreferences.self) private var preferences

    @State private var options = MediaBackupOptions()
    @State private var media: [StoredMediaFile] = []
    @State private var totalSize = 0
    @State private var progress: Double?
    @State private var export: Task<Void, Never>?
    @State private var createdBackup: CreatedBackup?
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent(
                        String(appLocalized: "Photos and videos"),
                        value: "\(media.count)"
                    )
                    LabeledContent(
                        String(appLocalized: "Size of the originals"),
                        value: Int64(totalSize).formatted(
                            .byteCount(style: .file).locale(AppFormatting.dateLocale)
                        )
                    )
                } footer: {
                    Text(
                        String(
                            appLocalized:
                                "The backup also holds your workouts, plans, exercises, gyms and body weights."
                        )
                    )
                }

                Section {
                    Toggle(String(appLocalized: "Reduce videos"), isOn: $options.reducesVideos)
                } footer: {
                    Text(
                        String(
                            appLocalized:
                                "Videos are saved with up to 1280 × 720 pixels. The backup gets smaller, creating it takes longer."
                        )
                    )
                }
                Section {
                    Toggle(
                        String(appLocalized: "Convert for other devices"),
                        isOn: $options.convertsFormats
                    )
                } footer: {
                    Text(
                        String(
                            appLocalized:
                                "Photos become JPEG and videos H.264, because some Android devices cannot show the formats of the iPhone. The files in the app stay as they are."
                        )
                    )
                }

                Section {
                    if let progress {
                        ProgressView(value: progress) {
                            Text(String(appLocalized: "Creating backup…"))
                        }
                    } else {
                        Button(String(appLocalized: "Create backup")) { create() }
                    }
                    if let problem {
                        Text(problem)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
            }
            .disabled(progress != nil)
            .navigationTitle(String(appLocalized: "Backup with photos and videos"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(appLocalized: "Cancel")) { dismiss() }
                }
            }
        }
        .interactiveDismissDisabled(progress != nil)
        .onAppear {
            guard progress == nil else { return }
            media = store.storedMediaFiles
            totalSize = media.reduce(0) { $0 + MediaConverter.size(of: $1.url) }
        }
        .onDisappear {
            // Also reached while the share sheet covers this view, when the file is still needed.
            guard createdBackup == nil else { return }
            export?.cancel()
        }
        .sheet(
            item: $createdBackup,
            onDismiss: {
                try? FileManager.default.removeItem(at: MediaBackupArchive.exportDirectory)
            }
        ) { backup in
            FileShareSheet(url: backup.url) { completed in
                createdBackup = nil
                if completed {
                    preferences.lastBackupAt = store.now()
                    dismiss()
                }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private func create() {
        problem = nil
        progress = 0
        let options = options
        let media = media
        let name = MediaBackupArchive.fileName(at: store.now())
        export = Task {
            do {
                let url = try await MediaBackupArchive.create(
                    document: store.exportBackupJSON(),
                    media: media,
                    options: options,
                    in: MediaBackupArchive.exportDirectory,
                    fileName: name,
                    progress: { progress = $0 }
                )
                createdBackup = CreatedBackup(url: url)
            } catch is CancellationError {
                // The user left the view.
            } catch {
                problem = MediaBackupProblem.message(for: error)
            }
            progress = nil
        }
    }
}

#Preview {
    MediaBackupSheet()
        .environment(GymStore.makePreviewStore(populated: true))
        .environment(AppPreferences())
}
