import GymCore
import SwiftUI

/// Asks at the start of a workout after a long break whether to begin with lighter weights. Closing it leaves the
/// decision to the suggestion of each exercise.
struct BreakNoticeSheet: View {
    @Environment(GymStore.self) private var store
    let viewModel: ActiveWorkoutViewModel

    private var items: [ActiveExerciseItem] {
        viewModel.exercises.filter { $0.breakWeeks != nil }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(items) { item in
                        row(item)
                    }
                } header: {
                    Text(
                        String(
                            appLocalized: "Start lighter? The reps stay the same as last time."
                        )
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondaryText)
                    .textCase(nil)
                }
            }
            .navigationTitle(String(appLocalized: "It has been a while"))
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) { answers }
        }
        .presentationDetents([.medium, .large])
        // The default of the smaller size is see-through and hard to read over the screen behind it.
        .presentationBackground(Color(.systemGroupedBackground))
    }

    private func row(_ item: ActiveExerciseItem) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(exerciseName(item))
                .font(.body.weight(.semibold))
            Text(String(appLocalized: "Last done \(item.breakWeeks ?? 0) weeks ago"))
                .font(.footnote)
                .foregroundStyle(.secondaryText)
            Text(change(item))
                .font(.subheadline)
        }
        .accessibilityElement(children: .combine)
    }

    private var answers: some View {
        VStack(spacing: 8) {
            Button {
                viewModel.applyAllBreakWeights()
            } label: {
                Text(String(appLocalized: "Apply to all"))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)

            Button {
                viewModel.showsBreakNotice = false
            } label: {
                Text(String(appLocalized: "Decide for each exercise"))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)

            Button {
                viewModel.keepAllWeightsAfterBreak()
            } label: {
                Text(String(appLocalized: "Keep all weights"))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderless)
        }
        .font(.body.weight(.semibold))
        .padding()
        .background(Color(.systemGroupedBackground))
    }

    private func exerciseName(_ item: ActiveExerciseItem) -> String {
        store.snapshot.exercises.first { $0.id == item.exerciseId }?.name
            ?? String(appLocalized: "Exercise")
    }

    private func change(_ item: ActiveExerciseItem) -> String {
        guard let lighter = item.openBreakWeight,
            let current = item.sets.first(where: { $0.type == .working })?.weight
        else { return String(appLocalized: "Weight stays the same") }
        let kind = store.snapshot.variants.first { $0.id == item.variantId }?.weightKind
        let unit = store.weightUnit(forGym: viewModel.gymId)
        let new = AppFormatting.formatWeight(lighter, kind: kind ?? .absolute, unit: unit)
        let old = AppFormatting.formatWeight(current, kind: kind ?? .absolute, unit: unit)
        return String(appLocalized: "\(new) instead of \(old)")
    }
}
