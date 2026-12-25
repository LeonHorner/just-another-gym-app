import GymCore
import SwiftUI

/// The plates to load, and the nearest possible weight when the plates cannot reach the target.
struct PlateBreakdownView: View {
    let breakdown: PlateBreakdown
    let kind: WeightKind
    let unit: WeightUnit

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(AppFormatting.formatPlates(breakdown, unit: unit))
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.tint)
            if !breakdown.isExact {
                Label(
                    AppFormatting.formatNearestWeight(breakdown, kind: kind, unit: unit),
                    systemImage: "exclamationmark.triangle.fill"
                )
                .font(.footnote.weight(.medium))
                .foregroundStyle(AppTheme.warningText(for: colorScheme))
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Shows the plates of the next set. Tapping it opens the plate sets of the gym.
struct PlateLoadButton: View {
    let variant: Variant
    let gym: Gym
    let weight: Double?
    let unit: WeightUnit
    let action: () -> Void

    private var plateSet: PlateSet? {
        gym.plateSet(forVariant: variant.id)
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "scalemass")
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    if let plateSet {
                        if let breakdown = variant.plateBreakdown(
                            forLoggedWeight: weight,
                            plateSet: plateSet
                        ) {
                            PlateBreakdownView(
                                breakdown: breakdown,
                                kind: variant.weightKind,
                                unit: unit
                            )
                        }
                        Text(caption(plateSet))
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                    } else {
                        Text(String(appLocalized: "Set up plates for this gym"))
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.tint)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.accentColor.opacity(0.12))
            )
        }
        .buttonStyle(.plain)
        .accessibilityHint(String(appLocalized: "Opens the plate sets of this gym"))
    }

    private func caption(_ plateSet: PlateSet) -> String {
        guard variant.weightKind == .absolute, let base = variant.baseWeight else {
            return plateSet.name
        }
        let formatted = AppFormatting.formatWeight(base, unit: unit)
        return "\(plateSet.name) · \(String(appLocalized: "Base weight: \(formatted)"))"
    }
}
