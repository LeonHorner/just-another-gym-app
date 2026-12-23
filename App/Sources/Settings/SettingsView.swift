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
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Binding var openCSVImportTrigger: Bool
    @Binding var openBackupImportTrigger: Bool

    @State private var showBackupExporter = false
    @State private var showBackupImporter = false
    @State private var showCSVImportSheet = false
    @State private var backupExportDoc: JSONBackupDocument?
    @State private var sharedBackup: SharedBackup?
    @State private var pendingWeightUnit: WeightUnit?
    @State private var backupPreview: BackupMergePreview?
    @State private var backupError: String?
    @State private var showDeleteWorkoutsDialog = false
    @State private var showDeletePlansDialog = false
    @State private var showDeleteAllAlert = false
    @State private var doneMessage: String?
    @State private var importMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section(String(localized: "Training")) {
                    Picker(
                        String(localized: "Weight unit"),
                        selection: Binding(
                            get: { store.weightUnit },
                            set: { unit in
                                guard unit != store.weightUnit else { return }
                                if store.snapshot.sessions.isEmpty {
                                    store.setWeightUnit(unit)
                                } else {
                                    pendingWeightUnit = unit
                                }
                            }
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

                Section {
                    if dynamicTypeSize.isAccessibilitySize {
                        Picker(
                            String(localized: "Appearance"),
                            selection: Binding(
                                get: { preferences.appearance },
                                set: { preferences.appearance = $0 }
                            )
                        ) {
                            ForEach(AppAppearance.allCases) { option in
                                Text(option.localizedTitle).tag(option)
                            }
                        }
                        .pickerStyle(.menu)

                        Picker(
                            String(localized: "Language"),
                            selection: Binding(
                                get: { preferences.language },
                                set: { preferences.language = $0 }
                            )
                        ) {
                            ForEach(AppLanguage.allCases) { option in
                                Text(option.localizedTitle).tag(option)
                            }
                        }
                        .pickerStyle(.menu)
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(String(localized: "Appearance"))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Picker(
                                String(localized: "Appearance"),
                                selection: Binding(
                                    get: { preferences.appearance },
                                    set: { preferences.appearance = $0 }
                                )
                            ) {
                                ForEach(AppAppearance.allCases) { option in
                                    Text(option.localizedTitle).tag(option)
                                }
                            }
                            .pickerStyle(.segmented)
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Text(String(localized: "Language"))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Picker(
                                String(localized: "Language"),
                                selection: Binding(
                                    get: { preferences.language },
                                    set: { preferences.language = $0 }
                                )
                            ) {
                                ForEach(AppLanguage.allCases) { option in
                                    Text(option.localizedTitle).tag(option)
                                }
                            }
                            .pickerStyle(.segmented)
                        }
                    }
                } header: {
                    Text(String(localized: "Appearance & Language"))
                } footer: {
                    if preferences.requiresRestartForLanguageChange {
                        Text(String(localized: "Restart the app to apply the language across all labels."))
                    }
                }

                Section(String(localized: "Backup & Data")) {
                    NavigationLink {
                        WorkoutHistoryView()
                    } label: {
                        LabeledContent(
                            String(localized: "Manage workouts"),
                            value: "\(store.snapshot.sessions.count)"
                        )
                    }

                    Button {
                        prepareBackupExport()
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(String(localized: "Export JSON backup"))
                                Text(lastBackupText)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }

                    Button {
                        shareBackup()
                    } label: {
                        Label(String(localized: "Share JSON backup"), systemImage: "square.and.arrow.up.on.square")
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

                Section(String(localized: "Delete data")) {
                    Button(role: .destructive) {
                        showDeleteWorkoutsDialog = true
                    } label: {
                        Label(String(localized: "Delete all workouts"), systemImage: "trash")
                    }
                    .disabled(store.snapshot.sessions.isEmpty)

                    Button(role: .destructive) {
                        showDeletePlansDialog = true
                    } label: {
                        Label(String(localized: "Delete all plans"), systemImage: "trash")
                    }
                    .disabled(store.snapshot.plans.isEmpty)

                    Button(role: .destructive) {
                        showDeleteAllAlert = true
                    } label: {
                        Label(String(localized: "Delete all data"), systemImage: "exclamationmark.triangle")
                    }
                    .disabled(
                        store.snapshot.sessions.isEmpty
                            && store.snapshot.plans.isEmpty
                            && store.snapshot.exercises.isEmpty
                            && store.snapshot.variants.isEmpty
                            && store.snapshot.gyms.isEmpty
                    )
                }

                Section(String(localized: "Privacy")) {
                    Text(String(localized: "All training data stays strictly on your device. No account, no analytics, and no automatic cloud sync."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section(String(localized: "About")) {
                    LabeledContent(
                        String(localized: "Version"),
                        value: AppVersion.label(infoDictionary: Bundle.main.infoDictionary)
                    )
                }
            }
            .navigationTitle(String(localized: "Settings"))
            .sheet(item: $sharedBackup) { backup in
                FileShareSheet(url: backup.url) { completed in
                    if completed {
                        preferences.lastBackupAt = store.now()
                    }
                    sharedBackup = nil
                }
                .presentationDetents([.medium, .large])
            }
            .alert(
                String(localized: "Switch to \(pendingWeightUnit?.rawValue ?? "")?"),
                isPresented: Binding(
                    get: { pendingWeightUnit != nil },
                    set: { if !$0 { pendingWeightUnit = nil } }
                ),
                presenting: pendingWeightUnit
            ) { unit in
                Button(String(localized: "Switch")) { store.setWeightUnit(unit) }
                Button(String(localized: "Cancel"), role: .cancel) {}
            } message: { unit in
                Text(
                    String(
                        localized: "Saved weights are not converted. 80 \(store.weightUnit.rawValue) becomes 80 \(unit.rawValue), also in your history and suggestions."
                    )
                )
            }
            .fileExporter(
                isPresented: $showBackupExporter,
                document: backupExportDoc,
                contentType: .json,
                defaultFilename: BackupFile.name(at: store.now())
            ) { result in
                switch result {
                case .success:
                    preferences.lastBackupAt = store.now()
                case .failure(let error):
                    backupError = error.localizedDescription
                }
            }
            .fileImporter(
                isPresented: $showBackupImporter,
                allowedContentTypes: [.json]
            ) { result in
                handleBackupFileSelection(result)
            }
            .sheet(
                item: Binding(
                    get: { backupPreview.map { IdentifiableBackupPreview(preview: $0) } },
                    set: { if $0 == nil { backupPreview = nil } }
                ),
                onDismiss: {
                    // An alert can only appear once the sheet is gone.
                    doneMessage = importMessage
                    importMessage = nil
                }
            ) { wrapper in
                BackupImportPreviewSheet(preview: wrapper.preview) {
                    store.mergeImportedSnapshot(wrapper.preview.document.snapshot)
                    backupPreview = nil
                    // A failed import is reported by the store.
                    if store.lastError == nil {
                        importMessage = String(localized: "Backup imported. New entries: \(wrapper.preview.totalAdditions).")
                    }
                }
            }
            .sheet(isPresented: $showCSVImportSheet) {
                CSVImportFlowView()
            }
            .confirmationDialog(
                String(localized: "Delete all workouts?"),
                isPresented: $showDeleteWorkoutsDialog,
                titleVisibility: .visible
            ) {
                Button(String(localized: "Delete all workouts"), role: .destructive) {
                    store.deleteAllSessions()
                    doneMessage = String(localized: "All workouts have been deleted.")
                }
                Button(String(localized: "Cancel"), role: .cancel) {}
            } message: {
                Text(String(localized: "Your plans, exercises, and gyms stay intact."))
            }
            .confirmationDialog(
                String(localized: "Delete all plans?"),
                isPresented: $showDeletePlansDialog,
                titleVisibility: .visible
            ) {
                Button(String(localized: "Delete all plans"), role: .destructive) {
                    store.deleteAllPlans()
                    doneMessage = String(localized: "All plans have been deleted.")
                }
                Button(String(localized: "Cancel"), role: .cancel) {}
            } message: {
                Text(String(localized: "Logged workouts, exercises, and gyms stay intact."))
            }
            .alert(
                String(localized: "Delete all data?"),
                isPresented: $showDeleteAllAlert
            ) {
                Button(String(localized: "Delete all data"), role: .destructive) {
                    store.deleteAllData()
                    store.addStandardExercises(useGerman: AppFormatting.currentLanguageIsGerman())
                    doneMessage = String(localized: "All local app data has been deleted.")
                }
                Button(String(localized: "Cancel"), role: .cancel) {}
            } message: {
                Text(String(localized: "This permanently deletes all workouts, plans, exercises, variants, gyms, and local media on this device. The standard exercises are added again. Export a JSON backup first if you want to keep a copy."))
            }
            .alert(
                String(localized: "Done"),
                isPresented: Binding(
                    get: { doneMessage != nil },
                    set: { if !$0 { doneMessage = nil } }
                )
            ) {
                Button(String(localized: "OK"), role: .cancel) { doneMessage = nil }
            } message: {
                Text(doneMessage ?? "")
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

    private var lastBackupText: String {
        guard let date = preferences.lastBackupAt else { return String(localized: "No backup yet") }
        return String(localized: "Last backup: \(date.formatted(date: .abbreviated, time: .shortened))")
    }

    private func shareBackup() {
        do {
            sharedBackup = SharedBackup(url: try BackupFile.writeTemporary(store.exportBackupJSON(), at: store.now()))
        } catch {
            backupError = error.localizedDescription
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
            backupPreview = try store.previewBackup(data)
        } catch {
            backupError = error.localizedDescription
        }
    }
}

private struct SharedBackup: Identifiable {
    let id = UUID()
    let url: URL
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
    .environment(AppPreferences())
}
