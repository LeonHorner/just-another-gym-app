import GymCore
import SwiftUI
import UniformTypeIdentifiers

/// Settings tab using inset-grouped native `Form`.
struct SettingsView: View {
    @Environment(GymStore.self) private var store
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Binding var openBackupImportTrigger: Bool

    @State private var showBackupImporter = false
    @State private var backupPreview: PendingBackupImport?
    @State private var showBackupSheet = false
    @State private var isReadingBackup = false
    @State private var backupError: String?
    @State private var showDeleteWorkoutsDialog = false
    @State private var showDeletePlansDialog = false
    @State private var showDeleteAllAlert = false
    @Environment(HealthSync.self) private var health: HealthSync?
    @State private var asksAboutBodyWeights = false
    @State private var doneMessage: String?
    @State private var importMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(
                        String(appLocalized: "Default weight unit"),
                        selection: Binding(
                            get: { store.weightUnit },
                            set: { store.setWeightUnit($0) }
                        )
                    ) {
                        Text("kg").tag(WeightUnit.kg)
                        Text("lb").tag(WeightUnit.lb)
                    }
                } footer: {
                    Text(
                        String(
                            appLocalized:
                                "Used without a gym, in statistics and for gyms without their own unit. Weights are converted; what you logged stays the same."
                        )
                    )
                }

                Section(String(appLocalized: "Training")) {
                    Toggle(
                        isOn: Binding(
                            get: { store.suggestsWeights },
                            set: { store.setSuggestsWeights($0) }
                        )
                    ) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(String(appLocalized: "Suggest weight and reps"))
                            Text(
                                String(
                                    appLocalized:
                                        "When off, sets start with the values from your last workout"
                                )
                            )
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                        }
                    }

                    if store.suggestsWeights {
                        heavierStartToggle
                    }

                    workoutColumnPicker

                    RestNotificationRows(
                        hasExplained: store.hasRequestedNotificationPermission
                    )

                    bodyWeightToggle

                    NavigationLink {
                        GymsManagementView()
                    } label: {
                        LabeledContent(
                            String(appLocalized: "Gyms"),
                            value: "\(store.snapshot.gyms.count)"
                        )
                    }
                }

                if let health {
                    Section {
                        NavigationLink(String(appLocalized: "Apple Health")) {
                            HealthSettingsView(health: health)
                        }
                    }
                }

                Section {
                    if dynamicTypeSize.isAccessibilitySize {
                        Picker(
                            String(appLocalized: "Appearance"),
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
                            String(appLocalized: "Language"),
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
                            Text(String(appLocalized: "Appearance"))
                                .font(.subheadline)
                                .foregroundStyle(.secondaryText)
                            Picker(
                                String(appLocalized: "Appearance"),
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
                            Text(String(appLocalized: "Language"))
                                .font(.subheadline)
                                .foregroundStyle(.secondaryText)
                            Picker(
                                String(appLocalized: "Language"),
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
                    Text(String(appLocalized: "Appearance & Language"))
                }

                Section {
                    NavigationLink {
                        WorkoutHistoryView()
                    } label: {
                        LabeledContent(
                            String(appLocalized: "Manage workouts"),
                            value: "\(store.snapshot.sessions.count)"
                        )
                    }

                    Button {
                        showBackupSheet = true
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(String(appLocalized: "Create backup"))
                                Text(backupStatusText)
                                    .font(.caption)
                                    .foregroundStyle(.secondaryText)
                            }
                        } icon: {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }

                    Button {
                        showBackupImporter = true
                    } label: {
                        HStack {
                            Label(
                                String(appLocalized: "Import backup"),
                                systemImage: "square.and.arrow.down"
                            )
                            if isReadingBackup {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(isReadingBackup)
                } header: {
                    Text(String(appLocalized: "Backup & Data"))
                }

                Section(String(appLocalized: "Delete data")) {
                    Button(role: .destructive) {
                        showDeleteWorkoutsDialog = true
                    } label: {
                        Label(String(appLocalized: "Delete all workouts"), systemImage: "trash")
                    }
                    .disabled(store.snapshot.sessions.isEmpty)

                    Button(role: .destructive) {
                        showDeletePlansDialog = true
                    } label: {
                        Label(String(appLocalized: "Delete all plans"), systemImage: "trash")
                    }
                    .disabled(store.snapshot.plans.isEmpty)

                    Button(role: .destructive) {
                        showDeleteAllAlert = true
                    } label: {
                        Label(
                            String(appLocalized: "Delete all data"),
                            systemImage: "exclamationmark.triangle"
                        )
                    }
                    .disabled(
                        store.snapshot.sessions.isEmpty
                            && store.snapshot.plans.isEmpty
                            && store.snapshot.exercises.isEmpty
                            && store.snapshot.variants.isEmpty
                            && store.snapshot.gyms.isEmpty
                            && store.snapshot.bodyWeights.isEmpty
                    )
                }

                Section(String(appLocalized: "Privacy")) {
                    Text(
                        String(
                            appLocalized:
                                "All training data stays strictly on your device. No account, no analytics, and no automatic cloud sync."
                        )
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
                }

                Section(String(appLocalized: "About")) {
                    LabeledContent(
                        String(appLocalized: "Version"),
                        value: AppVersion.label(infoDictionary: Bundle.main.infoDictionary)
                    )
                }
            }
            .navigationTitle(String(appLocalized: "Settings"))
            .fileImporter(
                isPresented: $showBackupImporter,
                allowedContentTypes: [.json, .zip]
            ) { result in
                handleBackupFileSelection(result)
            }
            .sheet(isPresented: $showBackupSheet) {
                BackupSheet()
            }
            .sheet(
                item: $backupPreview,
                onDismiss: {
                    MediaBackupArchive.discardUnpackedFiles()
                    // An alert can only appear once the sheet is gone.
                    doneMessage = importMessage
                    importMessage = nil
                }
            ) { pending in
                BackupImportPreviewSheet(preview: pending.preview, media: pending.media) {
                    // A failed import is reported by the store.
                    if let mediaCount = store.importBackup(
                        pending.preview.document.snapshot,
                        media: pending.media
                    ) {
                        store.localizeStandardExercises(
                            useGerman: AppFormatting.currentLanguageIsGerman()
                        )
                        let additions = pending.preview.totalAdditions + mediaCount
                        importMessage = String(
                            appLocalized: "Backup imported. New entries: \(additions)."
                        )
                    }
                    backupPreview = nil
                }
            }
            .confirmationDialog(
                String(appLocalized: "Delete all workouts?"),
                isPresented: $showDeleteWorkoutsDialog,
                titleVisibility: .visible
            ) {
                Button(String(appLocalized: "Delete all workouts"), role: .destructive) {
                    store.deleteAllSessions()
                    doneMessage = String(appLocalized: "All workouts have been deleted.")
                }
                Button(String(appLocalized: "Cancel"), role: .cancel) {}
            } message: {
                Text(String(appLocalized: "Your plans, exercises, and gyms stay intact."))
            }
            .confirmationDialog(
                String(appLocalized: "Delete all plans?"),
                isPresented: $showDeletePlansDialog,
                titleVisibility: .visible
            ) {
                Button(String(appLocalized: "Delete all plans"), role: .destructive) {
                    store.deleteAllPlans()
                    doneMessage = String(appLocalized: "All plans have been deleted.")
                }
                Button(String(appLocalized: "Cancel"), role: .cancel) {}
            } message: {
                Text(String(appLocalized: "Logged workouts, exercises, and gyms stay intact."))
            }
            .alert(
                String(appLocalized: "Delete all data?"),
                isPresented: $showDeleteAllAlert
            ) {
                Button(String(appLocalized: "Delete all data"), role: .destructive) {
                    store.deleteAllData()
                    store.addStandardExercises(useGerman: AppFormatting.currentLanguageIsGerman())
                    doneMessage = String(appLocalized: "All local app data has been deleted.")
                }
                Button(String(appLocalized: "Cancel"), role: .cancel) {}
            } message: {
                Text(
                    String(
                        appLocalized:
                            "This permanently deletes all workouts, plans, exercises, variants, gyms, body weights, and local media on this device. The standard exercises are added again. Create a backup with photos and videos first if you want to keep a copy."
                    )
                )
            }
            .alert(
                String(appLocalized: "Done"),
                isPresented: Binding(
                    get: { doneMessage != nil },
                    set: { if !$0 { doneMessage = nil } }
                )
            ) {
                Button(String(appLocalized: "OK"), role: .cancel) { doneMessage = nil }
            } message: {
                Text(doneMessage ?? "")
            }
            .alert(
                String(appLocalized: "Backup error"),
                isPresented: Binding(
                    get: { backupError != nil },
                    set: { if !$0 { backupError = nil } }
                )
            ) {
                Button(String(appLocalized: "OK"), role: .cancel) { backupError = nil }
            } message: {
                Text(backupError ?? "")
            }
            .onChange(of: openBackupImportTrigger) { _, newValue in
                if newValue {
                    showBackupImporter = true
                    openBackupImportTrigger = false
                }
            }
        }
    }

    private var heavierStartToggle: some View {
        Toggle(
            isOn: Binding(
                get: { store.progressionOptions.startsAtBestSet },
                set: { store.setStartsAtBestSet($0) }
            )
        ) {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(appLocalized: "Suggest a heavier start"))
                Text(
                    String(
                        appLocalized:
                            "If a later set was heavier and better than your first one, you start with its weight next time"
                    )
                )
                .font(.caption)
                .foregroundStyle(.secondaryText)
            }
        }
    }

    private var workoutColumnPicker: some View {
        let title = String(appLocalized: "Additional column in workout")
        let picker = Picker(
            title,
            selection: Binding(
                get: { store.workoutColumn },
                set: { store.setWorkoutColumn($0) }
            )
        ) {
            ForEach(WorkoutColumn.allCases) { column in
                Text(column.localizedTitle).tag(column)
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
            Text(store.workoutColumn.localizedExplanation)
                .font(.caption)
                .foregroundStyle(.secondaryText)
        }
    }

    private var bodyWeightToggle: some View {
        Toggle(
            isOn: Binding(
                get: { preferences.tracksBodyWeight },
                set: { isOn in
                    if isOn {
                        preferences.tracksBodyWeight = true
                    } else if store.snapshot.bodyWeights.isEmpty && !canDeleteHealthWeights {
                        turnOffBodyWeight()
                    } else {
                        asksAboutBodyWeights = true
                    }
                }
            )
        ) {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(appLocalized: "Track body weight"))
                Text(
                    String(
                        appLocalized:
                            "Shown in the Training tab, the statistics, the calendar and while logging sets"
                    )
                )
                .font(.caption)
                .foregroundStyle(.secondaryText)
            }
        }
        .alert(String(appLocalized: "Turn off body weight?"), isPresented: $asksAboutBodyWeights) {
            if store.snapshot.bodyWeights.isEmpty {
                Button(String(appLocalized: "Keep in Apple Health")) { turnOffBodyWeight() }
                Button(String(appLocalized: "Delete from Apple Health"), role: .destructive) {
                    turnOffBodyWeight(deletingHealthRecords: true)
                }
            } else {
                Button(String(appLocalized: "Keep entries")) { turnOffBodyWeight() }
                Button(String(appLocalized: "Delete entries"), role: .destructive) {
                    turnOffBodyWeight(deletingEntries: true)
                }
                if canDeleteHealthWeights {
                    Button(String(appLocalized: "Delete, also in Apple Health"), role: .destructive)
                    {
                        turnOffBodyWeight(deletingEntries: true, deletingHealthRecords: true)
                    }
                }
            }
            Button(String(appLocalized: "Cancel"), role: .cancel) {}
        } message: {
            let question = String(
                appLocalized:
                    "What should happen to your logged weights? If you keep them, they are back as soon as you turn it on again."
            )
            if store.snapshot.bodyWeights.isEmpty {
                Text(
                    String(
                        appLocalized:
                            "Apple Health still has weights that this app wrote. What should happen to them?"
                    )
                )
            } else if canDeleteHealthWeights {
                Text(
                    "\(question)\n\n\(String(appLocalized: "In Apple Health only entries written by this app are deleted."))"
                )
            } else {
                Text(question)
            }
        }
    }

    private var canDeleteHealthWeights: Bool {
        health?.hasRecords(of: .writeBodyWeight) == true
    }

    /// Hides everything about body weight and stops exchanging it with Apple Health.
    private func turnOffBodyWeight(
        deletingEntries: Bool = false,
        deletingHealthRecords: Bool = false
    ) {
        preferences.tracksBodyWeight = false
        health?.turnOffBodyWeight(deletingRecords: deletingHealthRecords)
        if deletingEntries {
            store.deleteAllBodyWeights()
        }
    }

    /// When the last backup was made and what one made now would add. This is shown where the backup is made
    /// and nowhere else, so that it informs without reminding.
    private var backupStatusText: String {
        var lines = [lastBackupText]
        let notInBackup = BackupStatus.workoutsNotInBackup(
            store.snapshot.sessions,
            lastBackupAt: preferences.lastBackupAt
        )
        if notInBackup > 0 {
            lines.append(
                String(
                    appLocalized:
                        "Not in a backup yet: \(AppFormatting.formatSessionCount(notInBackup))"
                )
            )
        }
        return lines.joined(separator: "\n")
    }

    private var lastBackupText: String {
        guard let date = preferences.lastBackupAt else {
            return String(appLocalized: "No backup yet")
        }
        return String(
            appLocalized:
                "Last backup: \(AppFormatting.formatDate(date, date: .abbreviated, time: .shortened))"
        )
    }

    private func handleBackupFileSelection(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            isReadingBackup = true
            Task {
                do {
                    backupPreview = try await readBackup(at: url)
                } catch {
                    MediaBackupArchive.discardUnpackedFiles()
                    backupError = MediaBackupProblem.message(for: error)
                }
                isReadingBackup = false
            }
        } catch {
            backupError = error.localizedDescription
        }
    }

    private func readBackup(at url: URL) async throws -> PendingBackupImport {
        let needsStop = url.startAccessingSecurityScopedResource()
        defer { if needsStop { url.stopAccessingSecurityScopedResource() } }
        guard try MediaBackupArchive.isArchive(url) else {
            return PendingBackupImport(
                preview: try store.previewBackup(Data(contentsOf: url)),
                media: nil
            )
        }
        let media = try await MediaBackupArchive.unpack(
            url,
            existingIds: store.storedMediaIds,
            into: MediaBackupArchive.unpackDirectory
        )
        return PendingBackupImport(preview: try store.previewBackup(media.document), media: media)
    }
}

/// A backup that was read and waits for the confirmation of the user.
private struct PendingBackupImport: Identifiable {
    let id = UUID()
    let preview: BackupMergePreview
    let media: UnpackedMediaBackup?
}

#Preview {
    SettingsView(openBackupImportTrigger: .constant(false))
        .environment(GymStore.makePreviewStore(populated: true))
        .environment(AppPreferences())
}
