import GymCore
import SwiftUI
import UniformTypeIdentifiers

/// Neutral CSV history import flow supporting Alpha Progression's three semicolon-separated CSV files.
struct CSVImportFlowView: View {
    enum FileKind: Identifiable {
        case plans
        case workouts
        case customExercises
        var id: Self { self }
    }

    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var plansCSV: String?
    @State private var workoutsCSV: String?
    @State private var customExercisesCSV: String?
    @State private var activeFileKind: FileKind?
    @State private var preview: CSVImportPreview?
    @State private var confirmedWarmUpKeys: Set<CSVSetKey> = []
    @State private var selectedMerges: Set<String> = []
    @State private var importError: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(String(localized: "Import semicolon-separated training history CSV files. Compatible with Alpha Progression's three export files (Plans, Workouts, Custom exercises)."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section(String(localized: "CSV files")) {
                    fileButton(title: String(localized: "Plans CSV"), isLoaded: plansCSV != nil, kind: .plans)
                    fileButton(title: String(localized: "Workouts CSV"), isLoaded: workoutsCSV != nil, kind: .workouts)
                    fileButton(title: String(localized: "Custom exercises CSV"), isLoaded: customExercisesCSV != nil, kind: .customExercises)

                    Button {
                        generatePreview()
                    } label: {
                        Label(String(localized: "Analyze files"), systemImage: "magnifyingglass")
                    }
                    .disabled(plansCSV == nil && workoutsCSV == nil && customExercisesCSV == nil)
                }

                if let preview {
                    Section(String(localized: "Preview summary")) {
                        LabeledContent(String(localized: "Exercises"), value: "\(preview.exercises.count)")
                        LabeledContent(String(localized: "Variants"), value: "\(preview.variants.count)")
                        LabeledContent(String(localized: "Plans"), value: "\(preview.plans.count)")
                        LabeledContent(String(localized: "Sessions"), value: "\(preview.sessions.count)")
                        Text(String(localized: "Imported variants start unassigned so you can assign them to gyms later."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if !preview.proposedWarmUps.isEmpty {
                        Section(String(localized: "Possible warm-up sets")) {
                            ForEach(preview.proposedWarmUps) { item in
                                let isOn = confirmedWarmUpKeys.contains(item.key)
                                Toggle(
                                    isOn: Binding(
                                        get: { isOn },
                                        set: { enabled in
                                            if enabled {
                                                confirmedWarmUpKeys.insert(item.key)
                                            } else {
                                                confirmedWarmUpKeys.remove(item.key)
                                            }
                                        }
                                    )
                                ) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.exerciseName)
                                            .font(.subheadline.weight(.medium))
                                        Text(
                                            "\(AppFormatting.formatNumber(item.firstWeight)) → \(AppFormatting.formatNumber(item.followingWeight)) \(store.weightUnit.rawValue)"
                                        )
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }

                    if !preview.mergeCandidates.isEmpty {
                        Section(String(localized: "Merge similar variants")) {
                            ForEach(preview.mergeCandidates) { candidate in
                                let isOn = selectedMerges.contains(candidate.id)
                                Toggle(
                                    isOn: Binding(
                                        get: { isOn },
                                        set: { enabled in
                                            if enabled {
                                                selectedMerges.insert(candidate.id)
                                            } else {
                                                selectedMerges.remove(candidate.id)
                                            }
                                        }
                                    )
                                ) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(candidate.exerciseName)
                                            .font(.subheadline.weight(.medium))
                                        Text("\(candidate.secondaryEquipment) → \(candidate.primaryEquipment)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }

                    if !preview.warnings.isEmpty {
                        Section(String(localized: "Warnings (\(preview.warnings.count))")) {
                            ForEach(preview.warnings.prefix(10)) { warning in
                                Text(String(localized: "Line \(warning.lineNumber): \(warning.message)"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle(String(localized: "Import CSV history"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel")) { dismiss() }
                }
                if let preview {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(String(localized: "Confirm import")) {
                            commitImport(preview: preview)
                        }
                    }
                }
            }
            .fileImporter(
                isPresented: Binding(
                    get: { activeFileKind != nil },
                    set: { if !$0 { activeFileKind = nil } }
                ),
                allowedContentTypes: [.commaSeparatedText, .plainText]
            ) { result in
                loadCSVFile(result)
            }
            .alert(
                String(localized: "CSV import error"),
                isPresented: Binding(
                    get: { importError != nil },
                    set: { if !$0 { importError = nil } }
                )
            ) {
                Button(String(localized: "OK"), role: .cancel) { importError = nil }
            } message: {
                Text(importError ?? "")
            }
        }
    }

    private func fileButton(title: String, isLoaded: Bool, kind: FileKind) -> some View {
        Button {
            activeFileKind = kind
        } label: {
            HStack {
                Text(title)
                    .foregroundStyle(.primary)
                Spacer()
                if isLoaded {
                    Label(String(localized: "Loaded"), systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.tint)
                } else {
                    Text(String(localized: "Choose"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(minHeight: 44)
        }
    }

    private func loadCSVFile(_ result: Result<URL, Error>) {
        guard let kind = activeFileKind else { return }
        activeFileKind = nil
        do {
            let url = try result.get()
            let needsStop = url.startAccessingSecurityScopedResource()
            defer { if needsStop { url.stopAccessingSecurityScopedResource() } }
            let text = try String(contentsOf: url, encoding: .utf8)
            switch kind {
            case .plans: plansCSV = text
            case .workouts: workoutsCSV = text
            case .customExercises: customExercisesCSV = text
            }
            preview = nil
        } catch {
            importError = error.localizedDescription
        }
    }

    private func generatePreview() {
        let built = AlphaProgressionImporter.preview(
            plansCSV: plansCSV,
            workoutsCSV: workoutsCSV,
            customExercisesCSV: customExercisesCSV,
            defaultWeightUnit: store.weightUnit,
            fallbackDate: store.now()
        )
        preview = built
        confirmedWarmUpKeys = Set(built.proposedWarmUps.map(\.key))
        selectedMerges = []
    }

    private func commitImport(preview: CSVImportPreview) {
        var mergeMap: [UUID: UUID] = [:]
        for candidate in preview.mergeCandidates where selectedMerges.contains(candidate.id) {
            mergeMap[candidate.secondaryVariantId] = candidate.primaryVariantId
        }
        let snapshot = AlphaProgressionImporter.finalizeImport(
            preview: preview,
            confirmedWarmUpKeys: confirmedWarmUpKeys,
            variantMerges: mergeMap,
            weightUnit: store.weightUnit
        )
        store.mergeImportedSnapshot(snapshot)
        dismiss()
    }
}
