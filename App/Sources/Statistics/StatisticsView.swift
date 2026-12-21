import Accessibility
import Charts
import GymCore
import SwiftUI

/// Metric displayed on the variant progress chart.
private enum ProgressMetric: String, CaseIterable, Identifiable {
    case estimated1RM
    case topSetWeight
    var id: Self { self }
}

/// Statistics tab powered exclusively by `GymCore.StatisticsEngine` and native Swift Charts.
struct StatisticsView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var period: StatisticsPeriod = .fourWeeks
    @State private var selectedVariantId: UUID?
    @State private var metric: ProgressMetric = .estimated1RM
    @State private var showDataTable = false
    @State private var selectedDate: Date?
    @State private var resetCandidate: StagnatingVariant?
    @State private var resetConfirmationMessage: String?

    private var frequencySummary: FrequencySummary {
        StatisticsEngine.frequency(
            sessions: store.snapshot.sessions,
            activePlanVersion: store.activePlan?.latestVersion,
            now: store.now(),
            calendar: .current,
            period: .twelveWeeks
        )
    }

    private var muscleVolumes: [MuscleVolume] {
        StatisticsEngine.muscleVolume(
            sessions: store.snapshot.sessions,
            variants: store.snapshot.variants,
            exercises: store.snapshot.exercises,
            period: period,
            now: store.now(),
            calendar: .current
        )
    }

    private var stagnating: [StagnatingVariant] {
        StatisticsEngine.stagnatingVariants(
            variants: store.snapshot.variants,
            sessions: store.snapshot.sessions
        )
    }

    private var variantsWithHistory: [Variant] {
        let usedIds = Set(store.snapshot.sessions.flatMap { $0.exercises.map(\.variantId) })
        return store.snapshot.variants.filter { usedIds.contains($0.id) }
    }

    private var activeVariant: Variant? {
        if let selectedVariantId,
            let match = variantsWithHistory.first(where: { $0.id == selectedVariantId })
        {
            return match
        }
        return variantsWithHistory.first
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.snapshot.sessions.isEmpty {
                    ContentUnavailableView(
                        String(localized: "No statistics yet"),
                        systemImage: "chart.xyaxis.line",
                        description: Text(String(localized: "Complete a workout or import your history to see volume, progress, and records."))
                    )
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            Picker(String(localized: "Period"), selection: $period) {
                                Text(String(localized: "Week")).tag(StatisticsPeriod.week)
                                Text(String(localized: "4 Weeks")).tag(StatisticsPeriod.fourWeeks)
                                Text(String(localized: "12 Weeks")).tag(StatisticsPeriod.twelveWeeks)
                            }
                            .pickerStyle(.segmented)

                            frequencyCard
                            muscleVolumeCard
                            progressChartCard
                            recordsCard
                            if !stagnating.isEmpty {
                                stagnationCard
                            }
                        }
                        .padding(.horizontal)
                        .padding(.bottom, 40)
                    }
                    .background(Color(.systemGroupedBackground))
                }
            }
            .navigationTitle(String(localized: "Statistics"))
            .alert(
                String(localized: "Manual weight reset"),
                isPresented: Binding(
                    get: { resetCandidate != nil },
                    set: { if !$0 { resetCandidate = nil } }
                )
            ) {
                Button(String(localized: "Cancel"), role: .cancel) { resetCandidate = nil }
                Button(String(localized: "Confirm reset note")) {
                    if let candidate = resetCandidate {
                        applyManualResetNote(candidate)
                    }
                    resetCandidate = nil
                }
            } message: {
                if let candidate = resetCandidate {
                    let kind = store.snapshot.variants.first(where: { $0.id == candidate.variantId })?.weightKind ?? .absolute
                    let target = AppFormatting.formatWeight(candidate.resetWeight, kind: kind, unit: store.weightUnit)
                    Text(
                        String(
                            localized: "Log a reset note on this variant suggesting \(target) for your next session. Your history stays untouched."
                        )
                    )
                }
            }
            .alert(
                String(localized: "Reset saved"),
                isPresented: Binding(
                    get: { resetConfirmationMessage != nil },
                    set: { if !$0 { resetConfirmationMessage = nil } }
                )
            ) {
                Button(String(localized: "OK"), role: .cancel) { resetConfirmationMessage = nil }
            } message: {
                Text(resetConfirmationMessage ?? "")
            }
        }
    }

    private var frequencyCard: some View {
        let summary = frequencySummary
        return VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "Frequency (12 weeks)"))
                .font(.headline)
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(AppFormatting.formatNumber(summary.sessionsPerWeek))
                            .font(.title.bold())
                        Text(String(localized: "sessions / week"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(summary.totalSessionsInWindow)")
                            .font(.title3.bold())
                        Text(String(localized: "total sessions"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(AppFormatting.formatNumber(summary.sessionsPerWeek))
                            .font(.title.bold())
                        Text(String(localized: "sessions / week"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(summary.totalSessionsInWindow)")
                            .font(.title3.bold())
                        Text(String(localized: "total sessions"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            if !summary.daysSinceTrainingDay.isEmpty {
                Divider()
                ForEach(summary.daysSinceTrainingDay) { recency in
                    let recencyText = recency.daysSinceLastSession.map { String(localized: "\($0) d ago") }
                        ?? String(localized: "Not yet")
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(recency.dayName)
                                .font(.subheadline)
                            Text(recencyText)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        HStack {
                            Text(recency.dayName)
                                .font(.subheadline)
                            Spacer()
                            Text(recencyText)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .solidCardStyle()
    }

    private var muscleVolumeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "Weekly muscle volume"))
                .font(.headline)
            if muscleVolumes.isEmpty {
                Text(String(localized: "No working sets recorded in this window."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(muscleVolumes) { entry in
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(AppFormatting.localizedMuscle(entry.muscle))
                                .font(.subheadline.weight(.medium))
                            Text(
                                "\(String(localized: "\(AppFormatting.formatNumber(entry.workingSets)) sets")) · \(AppFormatting.formatNumber(entry.tonnage)) \(store.weightUnit.rawValue)"
                            )
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                        }
                    } else {
                        HStack {
                            Text(AppFormatting.localizedMuscle(entry.muscle))
                                .font(.subheadline.weight(.medium))
                            Spacer()
                            Text(String(localized: "\(AppFormatting.formatNumber(entry.workingSets)) sets"))
                                .font(.subheadline.monospacedDigit())
                            Text("·")
                                .foregroundStyle(.tertiary)
                            Text("\(AppFormatting.formatNumber(entry.tonnage)) \(store.weightUnit.rawValue)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .solidCardStyle()
    }

    private var progressChartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    Text(String(localized: "Progress"))
                        .font(.headline)
                    Toggle(String(localized: "Table"), isOn: $showDataTable)
                        .toggleStyle(.button)
                        .frame(minHeight: 44)
                }
            } else {
                HStack {
                    Text(String(localized: "Progress"))
                        .font(.headline)
                    Spacer()
                    Toggle(String(localized: "Table"), isOn: $showDataTable)
                        .toggleStyle(.button)
                        .frame(minHeight: 44)
                }
            }

            if let variant = activeVariant {
                let points = StatisticsEngine.progress(for: variant.id, in: store.snapshot.sessions)
                Picker(
                    String(localized: "Variant"),
                    selection: Binding(
                        get: { variant.id },
                        set: { selectedVariantId = $0 }
                    )
                ) {
                    ForEach(variantsWithHistory) { item in
                        Text(variantDisplayName(item)).tag(item.id)
                    }
                }

                Picker(String(localized: "Metric"), selection: $metric) {
                    Text(String(localized: "Est. 1RM")).tag(ProgressMetric.estimated1RM)
                    Text(String(localized: "Top set")).tag(ProgressMetric.topSetWeight)
                }
                .pickerStyle(.segmented)

                if showDataTable {
                    ForEach(points.reversed()) { point in
                        let summaryText = "\(AppFormatting.formatNumber(point.topSetWeight)) × \(point.topSetReps) · 1RM \(AppFormatting.formatNumber(point.estimated1RM))"
                        if dynamicTypeSize.isAccessibilitySize {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(point.date.formatted(date: .abbreviated, time: .omitted))
                                    .font(.caption.weight(.medium))
                                Text(summaryText)
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        } else {
                            HStack {
                                Text(point.date.formatted(date: .abbreviated, time: .omitted))
                                    .font(.caption)
                                Spacer()
                                Text(summaryText)
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } else if !points.isEmpty {
                    let chartDescriptor = ProgressChartDescriptor(
                        title: variantDisplayName(variant),
                        unitLabel: store.weightUnit.rawValue,
                        points: points,
                        use1RM: metric == .estimated1RM
                    )
                    Chart(points) { point in
                        let value = metric == .estimated1RM ? point.estimated1RM : point.topSetWeight
                        LineMark(
                            x: .value(String(localized: "Date"), point.date),
                            y: .value(String(localized: "Load"), value)
                        )
                        .foregroundStyle(Color.accentColor)
                        PointMark(
                            x: .value(String(localized: "Date"), point.date),
                            y: .value(String(localized: "Load"), value)
                        )
                        .foregroundStyle(Color.accentColor)
                    }
                    .chartXSelection(value: $selectedDate)
                    .frame(height: 190)
                    .accessibilityChartDescriptor(chartDescriptor)

                    if let selectedDate,
                        let nearest = points.min(by: {
                            abs($0.date.timeIntervalSince(selectedDate)) < abs($1.date.timeIntervalSince(selectedDate))
                        })
                    {
                        Text(
                            "\(nearest.date.formatted(date: .abbreviated, time: .omitted)): \(AppFormatting.formatNumber(nearest.topSetWeight)) × \(nearest.topSetReps) (1RM \(AppFormatting.formatNumber(nearest.estimated1RM)) \(store.weightUnit.rawValue))"
                        )
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .solidCardStyle()
    }

    private var recordsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "Personal records"))
                .font(.headline)
            if let variant = activeVariant,
                let rec = StatisticsEngine.records(for: variant.id, in: store.snapshot.sessions)
            {
                LabeledContent(
                    String(localized: "Best weight"),
                    value: "\(AppFormatting.formatNumber(rec.bestWeight)) \(store.weightUnit.rawValue) × \(rec.bestWeightReps)"
                )
                LabeledContent(
                    String(localized: "Most reps at weight"),
                    value: "\(rec.bestRepsAtWeight.reps) × \(AppFormatting.formatNumber(rec.bestRepsAtWeight.weight)) \(store.weightUnit.rawValue)"
                )
                LabeledContent(
                    String(localized: "Best est. 1RM"),
                    value: "\(AppFormatting.formatNumber(rec.bestEstimated1RM)) \(store.weightUnit.rawValue)"
                )
            } else {
                Text(String(localized: "Log working sets to compute records."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .solidCardStyle()
    }

    private var stagnationCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(String(localized: "Stagnation detected"), systemImage: "exclamationmark.triangle.fill")
                .font(.headline)
                .foregroundStyle(AppTheme.warningText(for: colorScheme))

            ForEach(stagnating) { item in
                let variant = store.snapshot.variants.first { $0.id == item.variantId }
                let label = variant.map(variantDisplayName) ?? String(localized: "Variant")
                let formattedLoad = AppFormatting.formatWeight(
                    item.workingWeight,
                    kind: variant?.weightKind ?? .absolute,
                    unit: store.weightUnit
                )
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(label)
                                .font(.subheadline.weight(.semibold))
                            Text(
                                String(
                                    localized: "\(item.sessionsWithoutProgress) flat sessions at \(formattedLoad)"
                                )
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        Button {
                            resetCandidate = item
                        } label: {
                            Text(String(localized: "Reset"))
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.bordered)
                    }
                } else {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(label)
                                .font(.subheadline.weight(.semibold))
                            Text(
                                String(
                                    localized: "\(item.sessionsWithoutProgress) flat sessions at \(formattedLoad)"
                                )
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            resetCandidate = item
                        } label: {
                            Text(String(localized: "Reset"))
                                .frame(minWidth: 44, minHeight: 44)
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
        }
        .solidCardStyle()
    }

    private func variantDisplayName(_ variant: Variant) -> String {
        let exName = store.snapshot.exercises.first { $0.id == variant.exerciseId }?.name ?? String(localized: "Exercise")
        return "\(exName) · \(AppFormatting.localizedEquipment(variant.equipment))"
    }

    private func applyManualResetNote(_ candidate: StagnatingVariant) {
        guard var variant = store.snapshot.variants.first(where: { $0.id == candidate.variantId }) else { return }
        let resetText = AppFormatting.formatWeight(candidate.resetWeight, kind: variant.weightKind, unit: store.weightUnit)
        let note = "Manual reset suggested: \(resetText)"
        if !variant.settings.contains(note) {
            variant.settings = variant.settings.isEmpty ? note : "\(variant.settings)\n\(note)"
            store.saveVariant(variant)
        }
        resetConfirmationMessage = String(localized: "Saved reset note (\(resetText)) on \(variantDisplayName(variant)).")
    }
}

/// VoiceOver Audio Graph descriptor for the Swift Charts progress view.
private struct ProgressChartDescriptor: AXChartDescriptorRepresentable {
    let title: String
    let unitLabel: String
    let points: [VariantProgressPoint]
    let use1RM: Bool

    func makeChartDescriptor() -> AXChartDescriptor {
        let xLabels = points.map { $0.date.formatted(date: .abbreviated, time: .omitted) }
        let values = points.map { use1RM ? $0.estimated1RM : $0.topSetWeight }
        let minVal = values.min() ?? 0
        let maxVal = max(minVal + 1, values.max() ?? 1)

        let xAxis = AXCategoricalDataAxisDescriptor(
            title: String(localized: "Date"),
            categoryOrder: xLabels
        )
        let yAxis = AXNumericDataAxisDescriptor(
            title: use1RM
                ? String(localized: "Estimated 1RM (\(unitLabel))")
                : String(localized: "Top set (\(unitLabel))"),
            range: minVal...maxVal,
            gridlinePositions: []
        ) { value in
            "\(AppFormatting.formatNumber(value)) \(unitLabel)"
        }
        let dataPoints = zip(xLabels, values).map { label, val in
            AXDataPoint(x: label, y: val)
        }
        let series = AXDataSeriesDescriptor(name: title, isContinuous: true, dataPoints: dataPoints)
        return AXChartDescriptor(title: title, summary: nil, xAxis: xAxis, yAxis: yAxis, series: [series])
    }
}

#Preview {
    StatisticsView()
        .environment(GymStore.makePreviewStore(populated: true))
}
