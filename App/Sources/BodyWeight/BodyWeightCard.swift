import Charts
import GymCore
import SwiftUI

/// Latest body weight with its development. Without entries only a short row that offers to log one.
struct BodyWeightCard: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let onShowHistory: () -> Void
    let onAdd: () -> Void

    var body: some View {
        if let latest = BodyWeightLog.latest(in: store.snapshot.bodyWeights) {
            summary(latest)
        } else {
            emptyRow
        }
    }

    private var emptyRow: some View {
        Button(action: onAdd) {
            HStack(spacing: 12) {
                Image(systemName: "scalemass")
                    .font(.title3)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(appLocalized: "Log weight"))
                        .font(.headline)
                        .foregroundStyle(Color.primary)
                    Text(
                        String(
                            appLocalized:
                                "Optional. Helps with pull-ups, dips and other exercises that move your own body."
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(Color.secondaryText)
                    .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "plus")
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
            }
            .solidCardStyle()
        }
        .buttonStyle(.plain)
    }

    private func summary(_ latest: BodyWeightEntry) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            let header =
                dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout())
            header {
                Text(String(appLocalized: "Body weight"))
                    .font(.headline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(action: onAdd) {
                    Label(String(appLocalized: "Log"), systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: 32)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .fixedSize()
                .accessibilityLabel(String(appLocalized: "Log weight"))
            }
            Button(action: onShowHistory) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(AppFormatting.formatWeight(latest.weight, unit: store.weightUnit))
                            .font(.title.bold())
                        Text(caption(latest))
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                    let recent = BodyWeightLog.entries(
                        store.snapshot.bodyWeights,
                        in: .twelveWeeks,
                        now: store.now()
                    )
                    if recent.count > 1, !dynamicTypeSize.isAccessibilitySize {
                        BodyWeightChart(entries: recent, unit: store.weightUnit, isCompact: true)
                            .frame(width: 110, height: 44)
                            .accessibilityHidden(true)
                    }
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .solidCardStyle()
    }

    private func caption(_ latest: BodyWeightEntry) -> String {
        let now = store.now()
        let day =
            Calendar.current.isDate(latest.measuredAt, inSameDayAs: now)
            ? String(appLocalized: "Today")
            : AppFormatting.formatDate(latest.measuredAt, date: .abbreviated, time: .omitted)
        guard
            let change = BodyWeightLog.change(
                in: store.snapshot.bodyWeights,
                period: .twelveWeeks,
                now: now
            )
        else {
            return day
        }
        return
            "\(day) · \(AppFormatting.formatWeightChange(change, in: .twelveWeeks, unit: store.weightUnit))"
    }
}

/// Body weights over time. `entries` are sorted from old to new.
struct BodyWeightChart: View {
    let entries: [BodyWeightEntry]
    let unit: WeightUnit
    var isCompact = false

    private var values: [Double] {
        entries.map { unit.value(fromKilograms: $0.weight) }
    }

    /// Fits the measured range, because a body weight changes little compared with its size.
    private var valueRange: ClosedRange<Double> {
        let lowest = values.min() ?? 0
        let highest = values.max() ?? 0
        let margin = max(0.5, (highest - lowest) * 0.1)
        return (lowest - margin)...(highest + margin)
    }

    var body: some View {
        Chart(entries) { entry in
            let value = unit.value(fromKilograms: entry.weight)
            LineMark(
                x: .value(String(appLocalized: "Date"), entry.measuredAt),
                y: .value(String(appLocalized: "Weight"), value)
            )
            .foregroundStyle(Color.accentColor)
            if !isCompact || entry.id == entries.last?.id {
                PointMark(
                    x: .value(String(appLocalized: "Date"), entry.measuredAt),
                    y: .value(String(appLocalized: "Weight"), value)
                )
                .foregroundStyle(Color.accentColor)
            }
        }
        .chartYScale(domain: valueRange)
        .chartXAxis(isCompact ? .hidden : .automatic)
        .chartYAxis(isCompact ? .hidden : .automatic)
        .environment(\.locale, AppFormatting.dateLocale)
    }
}
