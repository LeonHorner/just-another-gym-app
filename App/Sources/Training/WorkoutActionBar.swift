import GymCore
import SwiftUI

/// Main button of the workout: check off the next set, continue with the next exercise or finish.
struct WorkoutActionBar: View {
    @Environment(GymStore.self) private var store
    let viewModel: ActiveWorkoutViewModel
    let item: ActiveExerciseItem
    let index: Int
    let weightUnit: WeightUnit
    let onCheckOff: (_ setIndex: Int) -> Void
    let onFinish: () -> Void

    var body: some View {
        let variant = item.variantId.flatMap { id in store.snapshot.variants.first { $0.id == id } }
        let kind = variant?.weightKind ?? .absolute
        let nextSetIndex = item.isSkipped ? nil : item.nextUnloggedSetIndex

        return VStack(spacing: 6) {
            if let setIdx = nextSetIndex {
                let row = item.sets[setIdx]
                let workingOrd = item.sets.workingOrdinal(at: setIdx)
                let setLabel = row.type == .warmUp ? "W" : String(workingOrd ?? (setIdx + 1))
                let buttonTitle: String = {
                    if kind != .bodyweight, let w = row.weight, let r = row.reps {
                        let wt = AppFormatting.formatWeight(w, kind: kind, unit: weightUnit)
                        return String(appLocalized: "Check off set \(setLabel) (\(wt) × \(r))")
                    } else if kind == .bodyweight, let r = row.reps {
                        return String(appLocalized: "Check off set \(setLabel) (BW × \(r))")
                    } else {
                        return String(appLocalized: "Check off set \(setLabel)")
                    }
                }()

                Button {
                    onCheckOff(setIdx)
                } label: {
                    Label(buttonTitle, systemImage: "checkmark")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
            } else if let nextExIdx = viewModel.nextOpenExerciseIndex(after: index) {
                let nextExName =
                    store.snapshot.exercises
                    .first(where: { $0.id == viewModel.exercises[nextExIdx].exerciseId })?.name
                    ?? String(appLocalized: "Exercise")
                Button {
                    viewModel.selectedExerciseIndex = nextExIdx
                } label: {
                    Label(
                        String(appLocalized: "Continue to \(nextExName)"),
                        systemImage: "arrow.right"
                    )
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
            } else {
                Button {
                    onFinish()
                } label: {
                    Label(
                        String(appLocalized: "Finish workout"),
                        systemImage: "checkmark.circle.fill"
                    )
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        // Twice the usual size. More would cut off the values and hide the sets behind the button.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(.secondarySystemGroupedBackground))
        .overlay(alignment: .top) {
            Divider()
        }
    }
}
