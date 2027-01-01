import Accessibility
import Charts
import GymCore
import SwiftUI

/// Metric displayed on the progress chart of a variant.
private enum ProgressMetric: Identifiable {
    case estimated1RM
    case topSetWeight
    case assistance
    case reps
    var id: Self { self }

    static func options(for metric: TrendMetric) -> [ProgressMetric] {
        switch metric {
        case .estimated1RM: [.estimated1RM, .topSetWeight]
        case .assistance: [.assistance]
        case .reps: [.reps]
        }
    }

    var title: String {
        switch self {
        case .estimated1RM: String(appLocalized: "Est. 1RM")
        case .topSetWeight, .assistance: String(appLocalized: "Top set")
        case .reps: String(appLocalized: "Reps")
        }
    }

    func axisTitle(unit: WeightUnit) -> String {
        switch self {
        case .estimated1RM: String(appLocalized: "Estimated 1RM (\(unit.rawValue))")
        case .topSetWeight, .assistance: String(appLocalized: "Top set (\(unit.rawValue))")
        case .reps: title
        }
    }

    func unitName(_ unit: WeightUnit) -> String? {
        self == .reps ? nil : unit.rawValue
    }

    /// A higher value is always better, so assistance is negative.
    func value(of point: VariantProgressPoint, unit: WeightUnit) -> Double {
        switch self {
        case .estimated1RM: unit.value(fromKilograms: point.estimated1RM)
        case .topSetWeight: unit.value(fromKilograms: point.topSetWeight)
        case .assistance: 0 - unit.value(fromKilograms: point.topSetWeight)
        case .reps: Double(point.topSetReps)
        }
    }
}

/// Progress and records of one variant, with the button that pins it to the statistics tab.
struct VariantStatisticsView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let variantId: UUID

    @State private var selectedMetric: ProgressMetric = .estimated1RM
    @State private var showDataTable = false
    @State private var selectedDate: Date?

    private var variant: Variant? {
        store.snapshot.variants.first { $0.id == variantId }
    }

    private var exerciseName: String {
        store.exerciseName(variant?.exerciseId)
    }

    private var displayName: String {
        guard let variant else { return exerciseName }
        return "\(exerciseName) · \(AppFormatting.variantName(variant))"
    }

    private var isPinned: Bool {
        store.pinnedVariantIds.contains(variantId)
    }

    var body: some View {
        let kind = variant?.weightKind ?? .absolute
        let points = StatisticsEngine.progress(
            for: variantId,
            in: store.snapshot.sessions,
            kind: kind
        )
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                stagnationCard
                if points.isEmpty {
                    Text(String(appLocalized: "No working sets logged yet."))
                        .foregroundStyle(.secondaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .solidCardStyle()
                } else {
                    progressCard(
                        points: points,
                        metrics: ProgressMetric.options(
                            for: StatisticsEngine.trendMetric(of: points, kind: kind)
                        ),
                        trend: store.variantTrends.first { $0.variantId == variantId }
                    )
                    recordsCard
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 40)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(exerciseName)
        .navigationSubtitle(variant.map(AppFormatting.variantName) ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    store.setPinned(!isPinned, variantId: variantId)
                } label: {
                    Label(
                        isPinned
                            ? String(appLocalized: "Unpin from statistics")
                            : String(appLocalized: "Pin to statistics"),
                        systemImage: isPinned ? "pin.fill" : "pin"
                    )
                }
                .sensoryFeedback(.selection, trigger: isPinned)
            }
        }
    }

    @ViewBuilder
    private var stagnationCard: some View {
        let items = store.stagnatingVariants.filter { $0.variantId == variantId }
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                StagnationTitle()
                ForEach(items) { item in
                    StagnationDetails(item: item, showsName: false)
                }
                if let hint = StagnationDetails.hint(for: items, store: store) {
                    Text(hint)
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .solidCardStyle()
        }
    }

    private func summary(of point: VariantProgressPoint, metric: ProgressMetric) -> String {
        let weight = AppFormatting.formatWeightNumber(point.topSetWeight, unit: store.weightUnit)
        switch metric {
        case .estimated1RM, .topSetWeight:
            let oneRM = AppFormatting.formatWeightNumber(
                point.estimated1RM,
                unit: store.weightUnit
            )
            return "\(weight) × \(point.topSetReps) · 1RM \(oneRM)"
        case .assistance:
            return "−\(weight) × \(point.topSetReps)"
        case .reps:
            return String(appLocalized: "\(String(point.topSetReps)) reps")
        }
    }

    /// The latest value in large, with the development in the last 12 weeks.
    private func latestValue(
        _ last: VariantProgressPoint,
        metric: ProgressMetric,
        trend: VariantTrend?
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Group {
                switch metric {
                case .estimated1RM:
                    Text(AppFormatting.formatWeight(last.estimated1RM, unit: store.weightUnit))
                case .topSetWeight, .assistance:
                    let weight = AppFormatting.formatWeight(
                        last.topSetWeight,
                        kind: variant?.weightKind ?? .absolute,
                        unit: store.weightUnit
                    )
                    Text("\(weight) × \(last.topSetReps)")
                case .reps:
                    Text(summary(of: last, metric: metric))
                }
            }
            .font(.title.bold())
            // The change belongs to the metric of the trend, which is not the weight of the top set.
            if metric != .topSetWeight, let trend,
                let change = AppFormatting.formatTrendChange(trend, unit: store.weightUnit)
            {
                Text(String(appLocalized: "\(change) in 12 weeks"))
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func progressCard(
        points: [VariantProgressPoint],
        metrics: [ProgressMetric],
        trend: VariantTrend?
    ) -> some View {
        let metric = metrics.contains(selectedMetric) ? selectedMetric : metrics[0]
        return VStack(alignment: .leading, spacing: 12) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    Text(String(appLocalized: "Progress"))
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Toggle(String(appLocalized: "Table"), isOn: $showDataTable)
                        .toggleStyle(.button)
                        .frame(minHeight: 44)
                }
            } else {
                HStack {
                    Text(String(appLocalized: "Progress"))
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Toggle(String(appLocalized: "Table"), isOn: $showDataTable)
                        .toggleStyle(.button)
                        .frame(minHeight: 44)
                }
            }

            if metrics.count > 1 {
                Picker(String(appLocalized: "Metric"), selection: $selectedMetric) {
                    ForEach(metrics) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            if let last = points.last {
                latestValue(last, metric: metric, trend: trend)
            }

            if showDataTable {
                ForEach(points.reversed()) { point in
                    let summaryText = summary(of: point, metric: metric)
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
                    title: displayName,
                    valueTitle: metric.axisTitle(unit: store.weightUnit),
                    points: points.map { ($0.date, metric.value(of: $0, unit: store.weightUnit)) },
                    unitName: metric.unitName(store.weightUnit)
                )
                Chart(points) { point in
                    let value = metric.value(of: point, unit: store.weightUnit)
                    LineMark(
                        x: .value(String(appLocalized: "Date"), point.date),
                        y: .value(metric.title, value)
                    )
                    .foregroundStyle(Color.accentColor)
                    PointMark(
                        x: .value(String(appLocalized: "Date"), point.date),
                        y: .value(metric.title, value)
                    )
                    .foregroundStyle(Color.accentColor)
                }
                .chartYScale(domain: .automatic(includesZero: false))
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
                        "\(AppFormatting.formatDate(nearest.date, date: .abbreviated, time: .omitted)): \(summary(of: nearest, metric: metric))"
                    )
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondaryText)
                }
            }
        }
        .solidCardStyle()
    }

    private var recordsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(appLocalized: "Personal records"))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            if let rec = StatisticsEngine.records(for: variantId, in: store.snapshot.sessions) {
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
}

/// VoiceOver Audio Graph descriptor for the Swift Charts progress view.
private struct ProgressChartDescriptor: AXChartDescriptorRepresentable {
    let title: String
    let valueTitle: String
    let points: [(date: Date, value: Double)]
    let unitName: String?

    func makeChartDescriptor() -> AXChartDescriptor {
        let xLabels = points.map {
            AppFormatting.formatDate($0.date, date: .abbreviated, time: .omitted)
        }
        let values = points.map(\.value)
        let minVal = values.min() ?? 0
        let maxVal = max(minVal + 1, values.max() ?? 1)

        let xAxis = AXCategoricalDataAxisDescriptor(
            title: String(appLocalized: "Date"),
            categoryOrder: xLabels
        )
        let yAxis = AXNumericDataAxisDescriptor(
            title: valueTitle,
            range: minVal...maxVal,
            gridlinePositions: []
        ) { value in
            [AppFormatting.formatNumber(value), unitName].compactMap { $0 }.joined(separator: " ")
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
    let store = GymStore.makePreviewStore(populated: true)
    NavigationStack {
        if let trend = store.variantTrends.first {
            VariantStatisticsView(variantId: trend.variantId)
        }
    }
    .environment(store)
}
