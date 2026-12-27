import GymCore
import SwiftUI

/// Asks at the start of a workout after a long break whether to begin with lighter weights. Closing it leaves the
/// decision to the suggestion of each exercise.
struct BreakNoticeSheet: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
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
                // Fixed below the list, large buttons would leave hardly any room for the weights.
                if dynamicTypeSize.isAccessibilitySize {
                    Section {
                        answers
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                }
            }
            .navigationTitle(String(appLocalized: "It has been a while"))
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                if !dynamicTypeSize.isAccessibilitySize {
                    answers
                        .padding()
                        .background(Color(.systemGroupedBackground))
                }
            }
        }
    }

    private func row(_ item: ActiveExerciseItem) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(exerciseName(item))
                .font(.body.weight(.semibold))
            Text(String(appLocalized: "Last done \(item.breakWeeks ?? 0) weeks ago"))
                .font(.footnote)
                .foregroundStyle(.secondaryText)
            change(item)
                .font(.subheadline)
        }
        .accessibilityElement(children: .combine)
    }

    private var answers: some View {
        VStack(spacing: 8) {
            Button {
                viewModel.applyAllBreakWeights(store: store)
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
    }

    private func exerciseName(_ item: ActiveExerciseItem) -> String {
        store.snapshot.exercises.first { $0.id == item.exerciseId }?.name
            ?? String(appLocalized: "Exercise")
    }

    @ViewBuilder
    private func change(_ item: ActiveExerciseItem) -> some View {
        if let lighter = item.openBreakWeight, let current = item.workingWeight {
            let kind =
                store.snapshot.variants.first { $0.id == item.variantId }?.weightKind ?? .absolute
            let unit = store.weightUnit(forGym: viewModel.gymId)
            let new = AppFormatting.formatWeight(lighter, kind: kind, unit: unit)
            let old = AppFormatting.formatWeight(current, kind: kind, unit: unit)
            let oldNumber = AppFormatting.formatSignedWeightCell(current, kind: kind, unit: unit)
            Text("\(Text(verbatim: oldNumber).strikethrough()) → \(Text(verbatim: new))")
                .accessibilityLabel(String(appLocalized: "\(new) instead of \(old)"))
        } else {
            Text(String(appLocalized: "Weight stays the same"))
        }
    }
}
