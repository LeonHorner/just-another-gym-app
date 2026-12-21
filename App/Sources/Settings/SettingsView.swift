import GymCore
import SwiftUI
import UniformTypeIdentifiers

/// Value-type `FileDocument` wrapper for exporting versioned JSON backups via `.fileExporter`.
struct JSONBackupDocument: FileDocument, Sendable {
    static let readableContentTypes: [UTType] = [.json]
    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// Settings tab using inset-grouped native `Form`.
struct SettingsView: View {
    @Environment(GymStore.self) private var store
    @Binding var openCSVImportTrigger: Bool
    @Binding var openBackupImportTrigger: Bool

    @State private var showBackupExporter = false
    @State private var showBackupImporter = false
    @State private var showCSVImportSheet = false
    @State private var backupExportDoc: JSONBackupDocument?
    @State private var shareBackupText: String?
    @State private var backupPreview: BackupMergePreview?
    @State private var backupError: String?

    var body: some View {
        NavigationStack {
            Form {
                Section(String(localized: "Training")) {
                    Picker(
                        String(localized: "Weight unit"),
                        selection: Binding(
                            get: { store.weightUnit },
                            set: { store.setWeightUnit($0) }
                        )
                    ) {
                        Text("kg").tag(WeightUnit.kg)
                        Text("lb").tag(WeightUnit.lb)
                    }
                    .pickerStyle(.segmented)

                    Toggle(
                        String(localized: "Show RIR column in workout"),
                        isOn: Binding(
                            get: { store.showRIRColumn },
                            set: { store.setShowRIRColumn($0) }
                        )
                    )

                    NavigationLink {
                        GymsManagementView()
                    } label: {
                        LabeledContent(
                            String(localized: "Gyms"),
                            value: "\(store.snapshot.gyms.count)"
                        )
                    }
                }

                Section(String(localized: "Backup & Data")) {
                    Button {
                        prepareBackupExport()
                    } label: {
                        Label(String(localized: "Export JSON backup"), systemImage: "square.and.arrow.up")
                    }

                    if let text = shareBackupText {
                        ShareLink(
                            item: text,
                            subject: Text(String(localized: "Just Another Gym App backup")),
                            message: Text(String(localized: "Versioned JSON backup"))
                        ) {
                            Label(String(localized: "Share JSON backup"), systemImage: "square.and.arrow.up.on.square")
                        }
                    }

                    Button {
                        showBackupImporter = true
                    } label: {
                        Label(String(localized: "Import JSON backup"), systemImage: "square.and.arrow.down")
                    }

                    Button {
                        showCSVImportSheet = true
                    } label: {
                        Label(String(localized: "Import CSV history"), systemImage: "doc.text")
                    }
                }

                Section(String(localized: "Privacy")) {
                    Text(String(localized: "All training data stays strictly on your device. No account, no analytics, and no automatic cloud sync."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(String(localized: "Settings"))
            .task(id: store.snapshot) {
                refreshShareBackupText()
            }
            .fileExporter(
                isPresented: $showBackupExporter,
                document: backupExportDoc,
                contentType: .json,
                defaultFilename: "just-another-gym-app-backup.json"
            ) { result in
                if case .failure(let error) = result {
                    backupError = error.localizedDescription
                }
            }
            .fileImporter(
                isPresented: $showBackupImporter,
                allowedContentTypes: [.json]
            ) { result in
                handleBackupFileSelection(result)
            }
            .sheet(item: Binding(
                get: { backupPreview.map { IdentifiableBackupPreview(preview: $0) } },
                set: { if $0 == nil { backupPreview = nil } }
            )) { wrapper in
                BackupImportPreviewSheet(preview: wrapper.preview) {
                    store.mergeImportedSnapshot(wrapper.preview.document.snapshot)
                    backupPreview = nil
                }
            }
            .sheet(isPresented: $showCSVImportSheet) {
                CSVImportFlowView()
            }
            .alert(
                String(localized: "Backup error"),
                isPresented: Binding(
                    get: { backupError != nil },
                    set: { if !$0 { backupError = nil } }
                )
            ) {
                Button(String(localized: "OK"), role: .cancel) { backupError = nil }
            } message: {
                Text(backupError ?? "")
            }
            .onChange(of: openCSVImportTrigger) { _, newValue in
                if newValue {
                    showCSVImportSheet = true
                    openCSVImportTrigger = false
                }
            }
            .onChange(of: openBackupImportTrigger) { _, newValue in
                if newValue {
                    showBackupImporter = true
                    openBackupImportTrigger = false
                }
            }
        }
    }

    private func refreshShareBackupText() {
        if let data = try? store.exportBackupJSON() {
            shareBackupText = String(data: data, encoding: .utf8)
        } else {
            shareBackupText = nil
        }
    }

    private func prepareBackupExport() {
        do {
            let data = try store.exportBackupJSON()
            backupExportDoc = JSONBackupDocument(data: data)
            showBackupExporter = true
        } catch {
            backupError = error.localizedDescription
        }
    }

    private func handleBackupFileSelection(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let needsStop = url.startAccessingSecurityScopedResource()
            defer { if needsStop { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            backupPreview = try BackupCodec.previewImport(data: data, existing: store.snapshot)
        } catch {
            backupError = error.localizedDescription
        }
    }
}

private struct IdentifiableBackupPreview: Identifiable {
    let id = UUID()
    let preview: BackupMergePreview
}

#Preview {
    SettingsView(
        openCSVImportTrigger: .constant(false),
        openBackupImportTrigger: .constant(false)
    )
    .environment(GymStore.makePreviewStore(populated: true))
}
