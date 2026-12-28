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
    @State private var showVariantPicker = false
    @Environment(\.tracksBodyWeight) private var tracksBodyWeight
    @State private var showsBodyWeights = false
    @State private var isAddingBodyWeight = false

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
            sessions: store.snapshot.sessions,
            currentTrainingDays: store.activePlan?.latestVersion?.days ?? [],
            // Without suggestions nothing starts heavier, so the stagnation is shown.
            options: store.suggestsWeights
                ? store.progressionOptions : ProgressionOptions(startsAtBestSet: false)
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
        // Starts with the exercise that was trained last.
        for session in store.snapshot.sessions.sorted(by: { $0.startedAt > $1.startedAt }) {
            for entry in session.exercises {
                if let match = variantsWithHistory.first(where: { $0.id == entry.variantId }) {
                    return match
                }
            }
        }
        return nil
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.snapshot.sessions.isEmpty {
                    ScrollView {
                        bodyWeightCard
                            .padding(.horizontal)
                        ContentUnavailableView(
                            String(appLocalized: "No statistics yet"),
                            systemImage: "chart.xyaxis.line",
                            description: Text(
                                String(
                                    appLocalized:
                                        "Complete a workout or import your history to see volume, progress, and records."
                                )
                            )
                        )
                        .padding(.top, 60)
                    }
                    .background(Color(.systemGroupedBackground))
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            bodyWeightCard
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
            .navigationTitle(String(appLocalized: "Statistics"))
            .navigationDestination(isPresented: $showsBodyWeights) {
                BodyWeightHistoryView()
            }
            .sheet(isPresented: $isAddingBodyWeight) {
                BodyWeightEditorSheet(entry: nil, store: store)
            }
            .sheet(isPresented: $showVariantPicker) {
                VariantPickerSheet(
                    title: String(appLocalized: "Choose exercise"),
                    options: VariantOption.sorted(
                        variantsWithHistory,
                        exercises: store.snapshot.exercises
                    ),
                    selectedId: activeVariant?.id
                ) { id in
                    selectedVariantId = id
                    selectedDate = nil
                }
            }
        }
    }

    @ViewBuilder
    private var bodyWeightCard: some View {
        if tracksBodyWeight {
            BodyWeightCard(
                onShowHistory: { showsBodyWeights = true },
                onAdd: { isAddingBodyWeight = true }
            )
        }
    }

    private var frequencyCard: some View {
        let summary = frequencySummary
        return VStack(alignment: .leading, spacing: 10) {
            Text(String(appLocalized: "Frequency (12 weeks)"))
                .font(.headline)
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(AppFormatting.formatNumber(summary.sessionsPerWeek))
                            .font(.title.bold())
                        Text(String(appLocalized: "sessions / week"))
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(summary.totalSessionsInWindow)")
                            .font(.title3.bold())
                        Text(String(appLocalized: "total sessions"))
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                    }
                }
            } else {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(AppFormatting.formatNumber(summary.sessionsPerWeek))
                            .font(.title.bold())
                        Text(String(appLocalized: "sessions / week"))
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(summary.totalSessionsInWindow)")
                            .font(.title3.bold())
                        Text(String(appLocalized: "total sessions"))
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                    }
                }
            }
            if !summary.daysSinceTrainingDay.isEmpty {
                Divider()
                ForEach(summary.daysSinceTrainingDay) { recency in
                    let recencyText =
                        recency.daysSinceLastSession.map { String(appLocalized: "\($0) d ago") }
                        ?? String(appLocalized: "Not yet")
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(recency.dayName)
                                .font(.subheadline)
                            Text(recencyText)
                                .font(.subheadline)
                                .foregroundStyle(.secondaryText)
                        }
                    } else {
                        HStack {
                            Text(recency.dayName)
                                .font(.subheadline)
                            Spacer()
                            Text(recencyText)
                                .font(.subheadline)
                                .foregroundStyle(.secondaryText)
                        }
                    }
                }
            }
        }
        .solidCardStyle()
    }

    private var muscleVolumeCard: some View {
        // Calculated once, because every bar needs the whole list.
        let volumes = muscleVolumes
        return VStack(alignment: .leading, spacing: 10) {
            Text(String(appLocalized: "Weekly muscle volume"))
                .font(.headline)
            Picker(String(appLocalized: "Period"), selection: $period) {
                Text(String(appLocalized: "Week")).tag(StatisticsPeriod.week)
                Text(String(appLocalized: "4 Weeks")).tag(StatisticsPeriod.fourWeeks)
                Text(String(appLocalized: "12 Weeks")).tag(StatisticsPeriod.twelveWeeks)
            }
            .pickerStyle(.segmented)
            if volumes.isEmpty {
                Text(String(appLocalized: "No working sets recorded in this window."))
                    .font(.subheadline)
                    .foregroundStyle(.secondaryText)
            } else {
                ForEach(volumes) { entry in
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(AppFormatting.localizedMuscle(entry.muscle))
                                .font(.subheadline.weight(.medium))
                            Text(
                                "\(AppFormatting.formatSetCount(entry.workingSets)) · \(AppFormatting.formatVolume(entry.tonnage, unit: store.weightUnit))"
                            )
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondaryText)
                        }
                    } else {
                        HStack {
                            Text(AppFormatting.localizedMuscle(entry.muscle))
                                .font(.subheadline.weight(.medium))
                            Spacer()
                            Text(AppFormatting.formatSetCount(entry.workingSets))
                                .font(.subheadline.monospacedDigit())
                            Text("·")
                                .foregroundStyle(.tertiary)
                            Text(AppFormatting.formatVolume(entry.tonnage, unit: store.weightUnit))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondaryText)
                        }
                    }
                    // Belongs to the numbers above it, so it is closer to them than to the next muscle group.
                    MuscleVolumeBar(share: MuscleVolumeBar.share(of: entry, in: volumes))
                        .padding(.top, -6)
                }
            }
        }
        .solidCardStyle()
    }

    private var progressChartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    Text(String(appLocalized: "Progress"))
                        .font(.headline)
                    Toggle(String(appLocalized: "Table"), isOn: $showDataTable)
                        .toggleStyle(.button)
                        .frame(minHeight: 44)
                }
            } else {
                HStack {
                    Text(String(appLocalized: "Progress"))
                        .font(.headline)
                    Spacer()
                    Toggle(String(appLocalized: "Table"), isOn: $showDataTable)
                        .toggleStyle(.button)
                        .frame(minHeight: 44)
                }
            }

            if let variant = activeVariant {
                let points = StatisticsEngine.progress(for: variant.id, in: store.snapshot.sessions)
                Button {
                    showVariantPicker = true
                } label: {
                    HStack {
                        Text(variantDisplayName(variant))
                            .multilineTextAlignment(.leading)
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption)
                    }
                    .frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.bordered)
                .accessibilityHint(String(appLocalized: "Choose exercise"))

                Picker(String(appLocalized: "Metric"), selection: $metric) {
                    Text(String(appLocalized: "Est. 1RM")).tag(ProgressMetric.estimated1RM)
                    Text(String(appLocalized: "Top set")).tag(ProgressMetric.topSetWeight)
                }
                .pickerStyle(.segmented)

                if showDataTable {
                    ForEach(points.reversed()) { point in
                        let summaryText =
                            "\(AppFormatting.formatWeightNumber(point.topSetWeight, unit: store.weightUnit)) × \(point.topSetReps) · 1RM \(AppFormatting.formatWeightNumber(point.estimated1RM, unit: store.weightUnit))"
                        if dynamicTypeSize.isAccessibilitySize {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(
                                    AppFormatting.formatDate(
                                        point.date,
                                        date: .abbreviated,
                                        time: .omitted
                                    )
                                )
                                .font(.caption.weight(.medium))
                                Text(summaryText)
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondaryText)
                            }
                        } else {
                            HStack {
                                Text(
                                    AppFormatting.formatDate(
                                        point.date,
                                        date: .abbreviated,
                                        time: .omitted
                                    )
                                )
                                .font(.caption)
                                Spacer()
                                Text(summaryText)
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondaryText)
                            }
                        }
                    }
                } else if !points.isEmpty {
                    let chartDescriptor = ProgressChartDescriptor(
                        title: variantDisplayName(variant),
                        unit: store.weightUnit,
                        points: points,
                        use1RM: metric == .estimated1RM
                    )
                    Chart(points) { point in
                        let value = store.weightUnit.value(
                            fromKilograms: metric == .estimated1RM
                                ? point.estimated1RM : point.topSetWeight
                        )
                        LineMark(
                            x: .value(String(appLocalized: "Date"), point.date),
                            y: .value(String(appLocalized: "Load"), value)
                        )
                        .foregroundStyle(Color.accentColor)
                        PointMark(
                            x: .value(String(appLocalized: "Date"), point.date),
                            y: .value(String(appLocalized: "Load"), value)
                        )
                        .foregroundStyle(Color.accentColor)
                    }
                    .chartXSelection(value: $selectedDate)
                    .frame(height: 190)
                    .accessibilityChartDescriptor(chartDescriptor)

                    if let selectedDate,
                        let nearest = points.min(by: {
                            abs($0.date.timeIntervalSince(selectedDate))
                                < abs($1.date.timeIntervalSince(selectedDate))
                        })
                    {
                        Text(
                            "\(AppFormatting.formatDate(nearest.date, date: .abbreviated, time: .omitted)): \(AppFormatting.formatWeightNumber(nearest.topSetWeight, unit: store.weightUnit)) × \(nearest.topSetReps) (1RM \(AppFormatting.formatWeightNumber(nearest.estimated1RM, unit: store.weightUnit)) \(store.weightUnit.rawValue))"
                        )
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondaryText)
                    }
                }
            }
        }
        .solidCardStyle()
    }

    private var recordsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(appLocalized: "Personal records"))
                .font(.headline)
            if let variant = activeVariant,
                let rec = StatisticsEngine.records(for: variant.id, in: store.snapshot.sessions)
            {
                LabeledContent(
                    String(appLocalized: "Best weight"),
                    value:
                        "\(AppFormatting.formatWeightNumber(rec.bestWeight, unit: store.weightUnit)) \(store.weightUnit.rawValue) × \(rec.bestWeightReps)"
                )
                LabeledContent(
                    String(appLocalized: "Most reps at weight"),
                    value:
                        "\(rec.bestRepsAtWeight.reps) × \(AppFormatting.formatWeightNumber(rec.bestRepsAtWeight.weight, unit: store.weightUnit)) \(store.weightUnit.rawValue)"
                )
                LabeledContent(
                    String(appLocalized: "Best est. 1RM"),
                    value:
                        "\(AppFormatting.formatWeightNumber(rec.bestEstimated1RM, unit: store.weightUnit)) \(store.weightUnit.rawValue)"
                )
            } else {
                Text(String(appLocalized: "Log working sets to compute records."))
                    .font(.subheadline)
                    .foregroundStyle(.secondaryText)
            }
        }
        .solidCardStyle()
    }

    private var stagnationCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(
                String(appLocalized: "Stagnation detected"),
                systemImage: "exclamationmark.triangle.fill"
            )
            .font(.headline)
            .foregroundStyle(AppTheme.warningText(for: colorScheme))

            if store.suggestsWeights,
                stagnating.contains(where: { $0.resetWeight != nil || $0.resetReps != nil })
            {
                Text(
                    String(
                        appLocalized:
                            "In the next workout you can apply the suggested reset with one tap."
                    )
                )
                .font(.subheadline)
                .foregroundStyle(.secondaryText)
            }

            ForEach(stagnating) { item in
                let variant = store.snapshot.variants.first { $0.id == item.variantId }
                let kind = variant?.weightKind ?? .absolute
                let load = AppFormatting.formatWeight(
                    item.workingWeight,
                    kind: kind,
                    unit: item.weightUnit
                )
                VStack(alignment: .leading, spacing: 2) {
                    Text(variant.map(variantDisplayName) ?? String(appLocalized: "Variant"))
                        .font(.subheadline.weight(.semibold))
                    if let dayName = store.trainingDayName(item.trainingDayId) {
                        Text(dayName)
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                    }
                    Text(
                        String(
                            appLocalized: "\(item.sessionsWithoutProgress) flat sessions at \(load)"
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
                    if store.suggestsWeights, let resetReps = item.resetReps {
                        let reps = resetReps.map(String.init).joined(separator: ", ")
                        Text(String(appLocalized: "Suggested repetitions: \(reps)"))
                            .font(.caption)
                    }
                    if store.suggestsWeights, let resetWeight = item.resetWeight {
                        let suggested = AppFormatting.formatWeight(
                            resetWeight,
                            kind: kind,
                            unit: item.weightUnit
                        )
                        Text(String(appLocalized: "Suggested weight: \(suggested)"))
                            .font(.caption)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .solidCardStyle()
    }

    private func variantDisplayName(_ variant: Variant) -> String {
        let exName =
            store.snapshot.exercises.first { $0.id == variant.exerciseId }?.name
            ?? String(appLocalized: "Exercise")
        return "\(exName) · \(AppFormatting.variantName(variant))"
    }
}

/// VoiceOver Audio Graph descriptor for the Swift Charts progress view.
private struct ProgressChartDescriptor: AXChartDescriptorRepresentable {
    let title: String
    let unit: WeightUnit
    let points: [VariantProgressPoint]
    let use1RM: Bool

    func makeChartDescriptor() -> AXChartDescriptor {
        let xLabels = points.map {
            AppFormatting.formatDate($0.date, date: .abbreviated, time: .omitted)
        }
        let values = points.map {
            unit.value(fromKilograms: use1RM ? $0.estimated1RM : $0.topSetWeight)
        }
        let minVal = values.min() ?? 0
        let maxVal = max(minVal + 1, values.max() ?? 1)

        let xAxis = AXCategoricalDataAxisDescriptor(
            title: String(appLocalized: "Date"),
            categoryOrder: xLabels
        )
        let yAxis = AXNumericDataAxisDescriptor(
            title: use1RM
                ? String(appLocalized: "Estimated 1RM (\(unit.rawValue))")
                : String(appLocalized: "Top set (\(unit.rawValue))"),
            range: minVal...maxVal,
            gridlinePositions: []
        ) { value in
            "\(AppFormatting.formatNumber(value)) \(unit.rawValue)"
        }
        let dataPoints = zip(xLabels, values).map { label, val in
            AXDataPoint(x: label, y: val)
        }
        let series = AXDataSeriesDescriptor(name: title, isContinuous: true, dataPoints: dataPoints)
        return AXChartDescriptor(
            title: title,
            summary: nil,
            xAxis: xAxis,
            yAxis: yAxis,
            series: [series]
        )
    }
}

#Preview {
    StatisticsView()
        .environment(GymStore.makePreviewStore(populated: true))
}
