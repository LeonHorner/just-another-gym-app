import GymCore
import SwiftUI
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif

/// Neutral CSV history import flow supporting Alpha Progression's three semicolon-separated CSV exports
/// via file picker, clipboard paste, or manual text input with live feedback and auto-analysis.
struct CSVImportFlowView: View {
    private struct LoadedCSVSource: Equatable {
        var text: String
        var sourceLabel: String
        var lineCount: Int
    }

    private enum FeedbackTone {
        case info
        case success
        case warning
        case error
    }

    private struct ImportFeedback {
        var tone: FeedbackTone
        var message: String
    }

    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var plansSource: LoadedCSVSource?
    @State private var workoutsSource: LoadedCSVSource?
    @State private var customExercisesSource: LoadedCSVSource?

    // Separate presentation flag from selected slot so SwiftUI clearing `isPresented`
    // before invoking the completion closure never drops the selected file kind.
    @State private var isFileImporterPresented = false
    @State private var pendingFileKind: CSVFileKind?

    @State private var showManualPaste = false
    @State private var manualPasteText = ""
    @State private var manualPasteTarget: CSVFileKind?

    @State private var preview: CSVImportPreview?
    @State private var confirmedWarmUpKeys: Set<CSVSetKey> = []
    @State private var selectedMerges: Set<String> = []
    @State private var feedback: ImportFeedback?
    @State private var completionSummary: String?

    private var hasAnySource: Bool {
        plansSource != nil || workoutsSource != nil || customExercisesSource != nil
    }

    private var canConfirmImport: Bool {
        guard let preview else { return false }
        return !(preview.exercises.isEmpty
            && preview.variants.isEmpty
            && preview.plans.isEmpty
            && preview.sessions.isEmpty)
    }

    private var totalSetsInPreview: Int {
        guard let preview else { return 0 }
        return preview.sessions.reduce(0) { sum, session in
            sum + session.exercises.reduce(0) { $0 + $1.sets.count }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if let feedback {
                    Section {
                        feedbackBanner(feedback)
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                    .listRowBackground(Color.clear)
                }

                Section {
                    Text(String(localized: "Import semicolon-separated training history CSV files. Compatible with Alpha Progression's three export files (Plans, Workouts, Custom exercises)."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section(String(localized: "Import from clipboard")) {
                    Button {
                        pasteFromClipboard(forcedKind: nil)
                    } label: {
                        Label(String(localized: "Paste CSV from clipboard"), systemImage: "doc.on.clipboard")
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }

                    DisclosureGroup(String(localized: "Paste text manually"), isExpanded: $showManualPaste) {
                        VStack(alignment: .leading, spacing: 10) {
                            Picker(String(localized: "CSV type"), selection: $manualPasteTarget) {
                                Text(String(localized: "Auto-detect")).tag(CSVFileKind?.none)
                                Text(String(localized: "Plans CSV")).tag(CSVFileKind?.some(.plans))
                                Text(String(localized: "Workouts CSV")).tag(CSVFileKind?.some(.workouts))
                                Text(String(localized: "Custom exercises CSV")).tag(CSVFileKind?.some(.customExercises))
                            }

                            TextEditor(text: $manualPasteText)
                                .font(.system(.caption, design: .monospaced))
                                .frame(minHeight: 110)
                                .padding(4)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(Color(.tertiarySystemFill))
                                )

                            Button {
                                applyManualPaste()
                            } label: {
                                Label(String(localized: "Analyze pasted text"), systemImage: "magnifyingglass")
                                    .frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(manualPasteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                        .padding(.vertical, 6)
                    }
                }

                Section(String(localized: "CSV files")) {
                    sourceRow(kind: .plans, title: String(localized: "Plans CSV"), source: plansSource)
                    sourceRow(kind: .workouts, title: String(localized: "Workouts CSV"), source: workoutsSource)
                    sourceRow(kind: .customExercises, title: String(localized: "Custom exercises CSV"), source: customExercisesSource)

                    if hasAnySource {
                        Button {
                            generatePreview(announceResult: true)
                        } label: {
                            Label(String(localized: "Analyze files"), systemImage: "magnifyingglass")
                                .frame(minHeight: 44)
                        }
                    }
                }

                if let preview {
                    Section(String(localized: "Preview summary")) {
                        LabeledContent(String(localized: "Exercises"), value: "\(preview.exercises.count)")
                        LabeledContent(String(localized: "Variants"), value: "\(preview.variants.count)")
                        LabeledContent(String(localized: "Plans"), value: "\(preview.plans.count)")
                        LabeledContent(String(localized: "Sessions"), value: "\(preview.sessions.count)")
                        LabeledContent(String(localized: "Sets"), value: "\(totalSetsInPreview)")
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
                            ForEach(preview.warnings.prefix(25)) { warning in
                                Text("\(warning.file) · \(String(localized: "Line \(warning.lineNumber): \(warning.message)"))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            if preview.warnings.count > 25 {
                                Text(String(localized: "And \(preview.warnings.count - 25) more warnings."))
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                }
            }
            .dismissibleKeyboard()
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
                        .disabled(!canConfirmImport)
                    }
                }
            }
            .fileImporter(
                isPresented: $isFileImporterPresented,
                allowedContentTypes: [.commaSeparatedText, .delimitedText, .plainText, .utf8PlainText, .data],
                onCompletion: { result in
                    loadCSVFile(result)
                }
            )
            .alert(
                String(localized: "Import completed"),
                isPresented: Binding(
                    get: { completionSummary != nil },
                    set: { if !$0 { completionSummary = nil } }
                )
            ) {
                Button(String(localized: "Done")) {
                    completionSummary = nil
                    dismiss()
                }
            } message: {
                Text(completionSummary ?? "")
            }
        }
    }

    // MARK: - Subviews

    private func feedbackBanner(_ feedback: ImportFeedback) -> some View {
        let iconName: String
        let fgColor: Color
        let bgColor: Color

        switch feedback.tone {
        case .info:
            iconName = "info.circle.fill"
            fgColor = Color.accentColor
            bgColor = Color.accentColor.opacity(0.10)
        case .success:
            iconName = "checkmark.circle.fill"
            fgColor = AppTheme.completedAccentText(for: colorScheme)
            bgColor = AppTheme.completedRowBackground(for: colorScheme)
        case .warning:
            iconName = "exclamationmark.triangle.fill"
            fgColor = AppTheme.warningText(for: colorScheme)
            bgColor = AppTheme.warningBackground(for: colorScheme)
        case .error:
            iconName = "xmark.octagon.fill"
            fgColor = .red
            bgColor = Color.red.opacity(0.12)
        }

        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: iconName)
                .foregroundStyle(fgColor)
            Text(feedback.message)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(bgColor)
        )
    }

    private func sourceRow(kind: CSVFileKind, title: String, source: LoadedCSVSource?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.body.weight(.medium))
                    if let source {
                        Label(
                            String(localized: "\(source.sourceLabel) · \(source.lineCount) lines"),
                            systemImage: "checkmark.circle.fill"
                        )
                        .font(.caption)
                        .foregroundStyle(.tint)
                    } else {
                        Text(String(localized: "Not loaded"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }

            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 8) {
                    sourceActionButtons(kind: kind, isLoaded: source != nil, expand: true)
                }
            } else {
                HStack(spacing: 8) {
                    sourceActionButtons(kind: kind, isLoaded: source != nil, expand: false)
                }
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func sourceActionButtons(kind: CSVFileKind, isLoaded: Bool, expand: Bool) -> some View {
        Button {
            pendingFileKind = kind
            isFileImporterPresented = true
        } label: {
            Label(String(localized: "File"), systemImage: "folder")
                .font(.subheadline.weight(.medium))
                .frame(maxWidth: expand ? .infinity : nil, minHeight: 44)
        }
        .buttonStyle(.bordered)

        Button {
            pasteFromClipboard(forcedKind: kind)
        } label: {
            Label(String(localized: "Paste"), systemImage: "doc.on.clipboard")
                .font(.subheadline.weight(.medium))
                .frame(maxWidth: expand ? .infinity : nil, minHeight: 44)
        }
        .buttonStyle(.bordered)

        if isLoaded {
            Button(role: .destructive) {
                clearSource(kind: kind)
            } label: {
                Label(String(localized: "Clear"), systemImage: "xmark.circle")
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: expand ? .infinity : nil, minHeight: 44)
            }
            .buttonStyle(.bordered)
        }
    }

    // MARK: - Actions

    private func loadCSVFile(_ result: Result<URL, Error>) {
        let requestedKind = pendingFileKind
        pendingFileKind = nil

        switch result {
        case .failure(let error):
            let nsError = error as NSError
            if nsError.domain == NSCocoaErrorDomain && nsError.code == NSUserCancelledError {
                return
            }
            setFeedback(.error, message: String(localized: "Could not load selected file: \(error.localizedDescription)"))
        case .success(let url):
            let needsStop = url.startAccessingSecurityScopedResource()
            defer { if needsStop { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                guard let text = AlphaProgressionImporter.decodeCSVData(data) else {
                    setFeedback(.error, message: String(localized: "The selected file is empty or could not be decoded as text."))
                    return
                }
                let target = resolveTargetKind(for: text, preferred: requestedKind)
                ingest(
                    text: text,
                    into: target.kind,
                    sourceLabel: url.lastPathComponent,
                    wasAutoRouted: target.wasAutoRouted
                )
            } catch {
                setFeedback(.error, message: String(localized: "Could not load selected file: \(error.localizedDescription)"))
            }
        }
    }

    private func pasteFromClipboard(forcedKind: CSVFileKind?) {
        #if canImport(UIKit)
        guard let raw = UIPasteboard.general.string,
            !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            setFeedback(.warning, message: String(localized: "Clipboard is empty. Copy an Alpha Progression CSV export first."))
            return
        }
        #else
        setFeedback(.warning, message: String(localized: "Clipboard paste is not available on this platform."))
        return
        #endif

        if let forcedKind {
            let target = resolveTargetKind(for: raw, preferred: forcedKind)
            ingest(
                text: raw,
                into: target.kind,
                sourceLabel: String(localized: "Clipboard"),
                wasAutoRouted: target.wasAutoRouted
            )
            return
        }

        if let detected = AlphaProgressionImporter.detectFileKind(raw) {
            ingest(
                text: raw,
                into: detected,
                sourceLabel: String(localized: "Clipboard"),
                wasAutoRouted: false
            )
        } else {
            manualPasteText = raw
            showManualPaste = true
            setFeedback(
                .warning,
                message: String(localized: "Could not detect the CSV type automatically. Pick a target type below and tap Analyze pasted text.")
            )
        }
    }

    private func applyManualPaste() {
        let trimmed = manualPasteText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            setFeedback(.warning, message: String(localized: "Paste CSV text before analyzing."))
            return
        }

        if let chosen = manualPasteTarget {
            ingest(
                text: manualPasteText,
                into: chosen,
                sourceLabel: String(localized: "Pasted text"),
                wasAutoRouted: false
            )
        } else if let detected = AlphaProgressionImporter.detectFileKind(manualPasteText) {
            ingest(
                text: manualPasteText,
                into: detected,
                sourceLabel: String(localized: "Pasted text"),
                wasAutoRouted: false
            )
        } else {
            setFeedback(
                .warning,
                message: String(localized: "Could not detect the CSV type automatically. Choose Plans, Workouts, or Custom exercises above.")
            )
        }
    }

    private func resolveTargetKind(for text: String, preferred: CSVFileKind?) -> (kind: CSVFileKind, wasAutoRouted: Bool) {
        let detected = AlphaProgressionImporter.detectFileKind(text)
        guard let preferred else {
            return (detected ?? .workouts, false)
        }
        if let detected, detected != preferred, source(for: detected) == nil {
            return (detected, true)
        }
        return (preferred, false)
    }

    private func source(for kind: CSVFileKind) -> LoadedCSVSource? {
        switch kind {
        case .plans: return plansSource
        case .workouts: return workoutsSource
        case .customExercises: return customExercisesSource
        }
    }

    private func clearSource(kind: CSVFileKind) {
        switch kind {
        case .plans: plansSource = nil
        case .workouts: workoutsSource = nil
        case .customExercises: customExercisesSource = nil
        }
        if hasAnySource {
            generatePreview(announceResult: false)
            setFeedback(.info, message: String(localized: "Cleared \(localizedKindName(kind))."))
        } else {
            preview = nil
            confirmedWarmUpKeys = []
            selectedMerges = []
            feedback = nil
        }
    }

    private func ingest(text: String, into kind: CSVFileKind, sourceLabel: String, wasAutoRouted: Bool) {
        let lineCount = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            .count
        let loaded = LoadedCSVSource(text: text, sourceLabel: sourceLabel, lineCount: lineCount)
        switch kind {
        case .plans: plansSource = loaded
        case .workouts: workoutsSource = loaded
        case .customExercises: customExercisesSource = loaded
        }

        let built = generatePreview(announceResult: false)
        let kindName = localizedKindName(kind)
        if !canConfirmImport {
            let warningSuffix = built.warnings.isEmpty
                ? ""
                : " \(String(localized: "Warnings (\(built.warnings.count))"))"
            setFeedback(
                .warning,
                message: String(localized: "Loaded \(kindName) (\(lineCount) lines), but no workouts, plans, or exercises were recognized.") + warningSuffix
            )
        } else {
            let summary = String(
                localized: "Found \(built.sessions.count) sessions, \(built.plans.count) plans, \(built.exercises.count) exercises."
            )
            if wasAutoRouted {
                setFeedback(
                    .info,
                    message: String(localized: "Detected as \(kindName) (\(lineCount) lines). \(summary)")
                )
            } else {
                setFeedback(
                    .success,
                    message: String(localized: "Loaded \(kindName) (\(lineCount) lines). \(summary)")
                )
            }
        }
    }

    @discardableResult
    private func generatePreview(announceResult: Bool) -> CSVImportPreview {
        let built = AlphaProgressionImporter.preview(
            plansCSV: plansSource?.text,
            workoutsCSV: workoutsSource?.text,
            customExercisesCSV: customExercisesSource?.text,
            defaultWeightUnit: store.weightUnit,
            fallbackDate: store.now(),
            timeZone: .current
        )
        preview = built
        confirmedWarmUpKeys = Set(built.proposedWarmUps.map(\.key))
        selectedMerges = []

        if announceResult {
            if built.exercises.isEmpty && built.variants.isEmpty && built.plans.isEmpty && built.sessions.isEmpty {
                setFeedback(
                    .warning,
                    message: String(localized: "No importable rows were found. Check the file format or warnings below.")
                )
            } else {
                setFeedback(
                    .success,
                    message: String(
                        localized: "Found \(built.sessions.count) sessions, \(built.plans.count) plans, \(built.exercises.count) exercises."
                    )
                )
            }
        }
        return built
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
        store.clearError()
        store.mergeImportedSnapshot(snapshot)
        if let error = store.lastError {
            setFeedback(.error, message: error)
            return
        }
        if store.activePlan == nil, let firstPlan = snapshot.plans.first {
            store.setActivePlan(firstPlan.id)
        }
        completionSummary = String(
            localized: "Imported \(snapshot.sessions.count) sessions, \(snapshot.plans.count) plans, \(snapshot.exercises.count) exercises, and \(snapshot.variants.count) variants."
        )
    }

    private func localizedKindName(_ kind: CSVFileKind) -> String {
        switch kind {
        case .plans: return String(localized: "Plans CSV")
        case .workouts: return String(localized: "Workouts CSV")
        case .customExercises: return String(localized: "Custom exercises CSV")
        }
    }

    private func setFeedback(_ tone: FeedbackTone, message: String) {
        feedback = ImportFeedback(tone: tone, message: message)
        AccessibilityNotification.Announcement(message).post()
    }
}
