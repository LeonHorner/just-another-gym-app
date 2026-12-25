import GymCore
import SwiftUI

/// Estimated calories of a workout, with a quiet hint while the body weight is missing or old.
struct WorkoutEnergyLine: View {
    @Environment(GymStore.self) private var store

    let startedAt: Date
    let durationSeconds: Int?
    let onLogWeight: () -> Void

    var body: some View {
        let bodyWeights = store.snapshot.bodyWeights
        let estimate = WorkoutEnergyEstimator.estimate(
            startedAt: startedAt,
            durationSeconds: durationSeconds,
            bodyWeights: bodyWeights
        )
        if estimate != nil || bodyWeights.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                if let estimate {
                    Text(String(appLocalized: "About \(estimate.kilocalories) kcal, estimated"))
                        .font(.subheadline)
                }
                if let estimate, estimate.isBodyWeightOutdated {
                    let weight = AppFormatting.formatWeight(
                        estimate.bodyWeight.weight,
                        unit: store.weightUnit
                    )
                    let day = AppFormatting.formatDate(
                        estimate.bodyWeight.measuredAt,
                        date: .abbreviated,
                        time: .omitted
                    )
                    hint(String(appLocalized: "Estimated with \(weight) from \(day)"))
                } else if bodyWeights.isEmpty {
                    hint(String(appLocalized: "Log your weight to estimate calories"))
                }
            }
        }
    }

    private func hint(_ text: String) -> some View {
        Button(action: onLogWeight) {
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondaryText)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(String(appLocalized: "Log weight"))
    }
}
