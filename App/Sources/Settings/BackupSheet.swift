import GymCore
import SwiftUI
import UniformTypeIdentifiers

/// A finished backup on disk, saved with `.fileExporter`.
private struct BackupDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json, .zip]
    let url: URL

    init(url: URL) {
        self.url = url
    }

    init(configuration: ReadConfiguration) throws {
        throw CocoaError(.featureUnsupported)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        try FileWrapper(url: url)
    }
}

/// Creates a backup of the data, with or without photos and videos, and then saves it to a file or shares it.
struct BackupSheet: View {
    private enum BackupContent {
        case data
        case withMedia
    }

    private struct CreatedBackup: Identifiable {
        let id = UUID()
        let url: URL
        let type: UTType
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(GymStore.self) private var store
    @Environment(AppPreferences.self) private var preferences

    @State private var content = BackupContent.data
    @State private var options = MediaBackupOptions()
    @State private var media: [StoredMediaFile] = []
    @State private var totalSize = 0
    @State private var progress: Double?
    @State private var export: Task<Void, Never>?
    /// Kept until this view closes or a choice changes, so that it can be saved or shared again after canceling.
    @State private var createdBackup: CreatedBackup?
    @State private var sharedBackup: CreatedBackup?
    @State private var isSaving = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(String(appLocalized: "Content"), selection: $content) {
                        Text(String(appLocalized: "Data only")).tag(BackupContent.data)
                        Text(String(appLocalized: "With photos and videos"))
                            .tag(BackupContent.withMedia)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                } footer: {
                    if content == .data {
                        Text(
                            String(
                                appLocalized:
                                    "Workouts, plans, exercises, gyms and body weights. Photos and videos are not included."
                            )
                        )
                    }
                }

                if content == .withMedia {
                    mediaSections
                }

                Section {
                    if let progress {
                        ProgressView(value: progress) {
                            Text(String(appLocalized: "Creating backup…"))
                        }
                    } else if let createdBackup {
                        Label(
                            String(appLocalized: "The backup is ready."),
                            systemImage: "checkmark.circle.fill"
                        )
                        Button(String(appLocalized: "Save to Files")) { isSaving = true }
                        Button(String(appLocalized: "Share")) { sharedBackup = createdBackup }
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
            .navigationTitle(String(appLocalized: "Create backup"))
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
        .onChange(of: options) { discardBackup() }
        .onChange(of: content) { discardBackup() }
        .onDisappear {
            // Also reached while saving or sharing covers this view, when the file is still needed.
            guard sharedBackup == nil, !isSaving else { return }
            export?.cancel()
            discardBackup()
        }
        .sheet(item: $sharedBackup) { backup in
            FileShareSheet(url: backup.url) { completed in
                sharedBackup = nil
                if completed { finish() }
            }
            .presentationDetents([.medium, .large])
        }
        .fileExporter(
            isPresented: $isSaving,
            document: createdBackup.map { BackupDocument(url: $0.url) },
            contentType: createdBackup?.type ?? .json,
            defaultFilename: createdBackup?.url.lastPathComponent
        ) { result in
            switch result {
            case .success: finish()
            case .failure(let error): problem = error.localizedDescription
            }
        }
    }

    @ViewBuilder
    private var mediaSections: some View {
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
    }

    private func finish() {
        preferences.lastBackupAt = store.now()
        dismiss()
    }

    private func discardBackup() {
        if let createdBackup {
            try? FileManager.default.removeItem(at: createdBackup.url)
        }
        createdBackup = nil
        problem = nil
        try? FileManager.default.removeItem(at: MediaBackupArchive.exportDirectory)
    }

    private func create() {
        problem = nil
        guard content == .withMedia else {
            do {
                createdBackup = CreatedBackup(
                    url: try BackupFile.writeTemporary(store.exportBackupJSON(), at: store.now()),
                    type: .json
                )
            } catch {
                problem = error.localizedDescription
            }
            return
        }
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
                createdBackup = CreatedBackup(url: url, type: .zip)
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
    BackupSheet()
        .environment(GymStore.makePreviewStore(populated: true))
        .environment(AppPreferences())
}
