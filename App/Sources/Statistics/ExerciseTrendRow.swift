import GymCore
import SwiftUI

/// Name and latest values of a variant with its development in the last 12 weeks.
struct ExerciseTrendRow: View {
    enum Detail {
        case topSet
        case lastTrained
    }

    @Environment(GymStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let trend: VariantTrend
    let isStagnating: Bool
    let detail: Detail

    var body: some View {
        let variant = store.snapshot.variants.first { $0.id == trend.variantId }
        let name = store.exerciseName(variant?.exerciseId)
        let details = [variant.map(AppFormatting.variantName), detailText(variant)]
            .compactMap { $0 }
            .joined(separator: " · ")
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 8))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.primary)
                Text(details)
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !dynamicTypeSize.isAccessibilitySize {
                Sparkline(values: trend.values)
                    .frame(width: 60, height: 24)
            }
            development
                .frame(
                    minWidth: dynamicTypeSize.isAccessibilitySize ? nil : 72,
                    alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing
                )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(spokenValue(details: details))
    }

    @ViewBuilder
    private var development: some View {
        if isStagnating {
            Label(String(appLocalized: "Stagnation"), systemImage: "exclamationmark.triangle.fill")
                .labelStyle(.titleAndIcon)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(AppTheme.warningText(for: colorScheme))
                .fixedSize()
        } else if let change = AppFormatting.formatTrendChange(trend, unit: store.weightUnit) {
            Text(change)
                .font(.footnote.weight(.semibold).monospacedDigit())
                .foregroundStyle(Color.primary)
                .fixedSize()
        }
    }

    private func detailText(_ variant: Variant?) -> String {
        switch detail {
        case .topSet: AppFormatting.formatTopSet(trend, variant: variant, unit: store.weightUnit)
        case .lastTrained: AppFormatting.formatAge(of: trend.lastTrainedAt, now: store.now())
        }
    }

    private func spokenValue(details: String) -> String {
        var parts = [details]
        if isStagnating {
            parts.append(String(appLocalized: "Stagnation"))
        }
        if let change = AppFormatting.formatTrendChange(trend, unit: store.weightUnit) {
            let inPeriod = String(appLocalized: "\(change) in 12 weeks")
            parts.append(
                trend.metric == .estimated1RM
                    ? "\(String(appLocalized: "Est. 1RM")) \(inPeriod)" : inPeriod
            )
        }
        return parts.joined(separator: ", ")
    }
}

/// Exercise of the plan without logged sets.
struct UntrainedExerciseRow: View {
    let name: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name)
                .font(.subheadline.weight(.semibold))
            Text(String(appLocalized: "Not trained yet"))
                .font(.caption)
                .foregroundStyle(.secondaryText)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Line without axes. The numbers next to it say the same, so VoiceOver skips it.
struct Sparkline: View {
    let values: [Double]

    private static let dotRadius: CGFloat = 3

    /// Points from left to right, with the highest value at the top. Equal values lie in the middle.
    nonisolated static func points(_ values: [Double], in size: CGSize) -> [CGPoint] {
        guard let lowest = values.min(), let highest = values.max() else { return [] }
        let range = highest - lowest
        return values.enumerated().map { index, value in
            let x = values.count > 1 ? Double(index) / Double(values.count - 1) : 1
            let y = range > 0 ? (highest - value) / range : 0.5
            return CGPoint(x: x * size.width, y: y * size.height)
        }
    }

    var body: some View {
        Canvas { context, size in
            let inset = Self.dotRadius
            let points = Self.points(
                values,
                in: CGSize(width: size.width - 2 * inset, height: size.height - 2 * inset)
            )
            .map { CGPoint(x: $0.x + inset, y: $0.y + inset) }
            guard let last = points.last else { return }
            context.stroke(
                Path { $0.addLines(points) },
                with: .style(.tint),
                style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
            )
            let dot = CGRect(
                x: last.x - inset,
                y: last.y - inset,
                width: 2 * inset,
                height: 2 * inset
            )
            context.fill(Path(ellipseIn: dot), with: .style(.tint))
        }
        .accessibilityHidden(true)
    }
}

#Preview {
    let store = GymStore.makePreviewStore(populated: true)
    List(store.variantTrends) { trend in
        ExerciseTrendRow(trend: trend, isStagnating: false, detail: .topSet)
    }
    .environment(store)
}
