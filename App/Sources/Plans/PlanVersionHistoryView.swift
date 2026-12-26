import GymCore
import SwiftUI

/// Browseable chronological list of all immutable `PlanVersion` snapshots for a plan.
struct PlanVersionHistoryView: View {
    @Environment(GymStore.self) private var store
    let plan: Plan

    private var versionsNewestFirst: [PlanVersion] {
        plan.versions.sorted { $0.createdAt > $1.createdAt }
    }

    var body: some View {
        List {
            ForEach(Array(versionsNewestFirst.enumerated()), id: \.element.id) { idx, version in
                Section {
                    if let reason = version.reason, !reason.isEmpty {
                        Text(reason)
                            .font(.subheadline)
                            .foregroundStyle(.secondaryText)
                    }
                    ForEach(version.days) { day in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(day.name)
                                .font(.body.weight(.medium))
                            if day.exercises.isEmpty {
                                Text(String(appLocalized: "No exercises in this day."))
                                    .font(.caption)
                                    .foregroundStyle(.secondaryText)
                            }
                            let labels = day.exercises.supersetLabels
                            ForEach(Array(day.exercises.enumerated()), id: \.offset) {
                                index,
                                exercise in
                                Text(exerciseLine(exercise, label: labels[index]))
                                    .font(.caption)
                                    .foregroundStyle(.secondaryText)
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text(String(appLocalized: "Version \(versionsNewestFirst.count - idx)"))
                        Spacer()
                        Text(
                            AppFormatting.formatDate(
                                version.createdAt,
                                date: .abbreviated,
                                time: .shortened
                            )
                        )
                    }
                }
            }
        }
        .navigationTitle(String(appLocalized: "Version history"))
    }

    private func exerciseLine(_ exercise: PlanExercise, label: String) -> String {
        let name =
            store.snapshot.exercises.first { $0.id == exercise.exerciseId }?.name
            ?? String(appLocalized: "Exercise")
        let warmUps =
            exercise.warmUpSets > 0
            ? " · " + String(appLocalized: "Warm-up sets: \(exercise.warmUpSets)") : ""
        return
            "\(label). \(name) · \(exercise.sets)×\(AppFormatting.formatRepRange(exercise.repRange))\(warmUps)"
    }
}
