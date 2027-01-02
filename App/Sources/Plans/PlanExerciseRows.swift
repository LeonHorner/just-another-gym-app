import GymCore
import SwiftUI

/// Exercises of one day of a draft, as rows of a form. Used for the days of a plan and for a planned single workout.
struct PlanExerciseRows: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @Binding var draft: PlanDraft
    @Binding var openExercises: Set<PlanEditorExerciseKey>
    let dayIndex: Int
    /// Indents the rows below the row of their day.
    var leadingPadding: CGFloat = 0
    var showsNote = false
    let onAddExercise: () -> Void

    var body: some View {
        ForEach(draft.days[dayIndex].exercises.indices, id: \.self) { index in
            row(exerciseIndex: index)
                .padding(.leading, leadingPadding)
        }
        .onDelete { offsets in
            draft.removeExercises(at: offsets, fromDay: dayIndex)
        }
        .onMove { source, destination in
            draft.moveExercise(from: source, to: destination, inDay: dayIndex)
        }

        Button(action: onAddExercise) {
            Label(String(appLocalized: "Add exercise"), systemImage: "plus.circle")
        }
        .padding(.leading, leadingPadding)
    }

    private func note(exerciseIndex: Int) -> Binding<String> {
        Binding(
            get: { draft.days[dayIndex].exercises[exerciseIndex].note ?? "" },
            set: { draft.days[dayIndex].exercises[exerciseIndex].note = $0.isEmpty ? nil : $0 }
        )
    }

    private func row(exerciseIndex: Int) -> some View {
        let exId = draft.days[dayIndex].exercises[exerciseIndex].exerciseId
        let exerciseName =
            store.snapshot.exercises.first { $0.id == exId }?.name
            ?? String(appLocalized: "Exercise")
        let label = draft.days[dayIndex].exercises.supersetLabels[exerciseIndex]
        let key = PlanEditorExerciseKey(day: draft.days[dayIndex], index: exerciseIndex)
        let isExpanded = openExercises.contains(key)
        let warmUpCount = draft.days[dayIndex].exercises[exerciseIndex].warmUpSets
        let setCount = draft.days[dayIndex].exercises[exerciseIndex].sets
        let range = draft.days[dayIndex].exercises[exerciseIndex].repRange
        let defaultRest = store.snapshot.exercises.defaultRestSeconds(of: exId)
        let defaultRestText = "\(defaultRest) s"

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                ExpandableRowButton(
                    title: "\(label). \(exerciseName)",
                    summary: AppFormatting.formatPlanExercise(
                        draft.days[dayIndex].exercises[exerciseIndex],
                        exercises: store.snapshot.exercises
                    ),
                    isExpanded: isExpanded,
                    titleFont: .subheadline.weight(.medium)
                ) {
                    if isExpanded {
                        openExercises.remove(key)
                    } else {
                        openExercises.insert(key)
                    }
                } accessory: {
                    if label.last?.isLetter == true {
                        SupersetIcon()
                    }
                }
                exerciseActionsMenu(exerciseIndex: exerciseIndex)
            }

            if isExpanded {
                Stepper(
                    String(appLocalized: "Warm-up sets: \(warmUpCount)"),
                    value: $draft.days[dayIndex].exercises[exerciseIndex].warmUpSets,
                    in: 0...5
                )
                .editorStepperRow()

                Stepper(
                    String(appLocalized: "Sets: \(setCount)"),
                    value: $draft.days[dayIndex].exercises[exerciseIndex].sets,
                    in: 1...12
                )
                .editorStepperRow()

                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(String(appLocalized: "Reps"))
                            .font(.subheadline)
                            .foregroundStyle(.secondaryText)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                repPresetButtons(
                                    exerciseIndex: exerciseIndex,
                                    range: range
                                )
                            }
                        }
                    }
                } else {
                    HStack(spacing: 8) {
                        Text(String(appLocalized: "Reps"))
                            .font(.subheadline)
                            .foregroundStyle(.secondaryText)
                        Spacer()
                        repPresetButtons(
                            exerciseIndex: exerciseIndex,
                            range: range
                        )
                    }
                }

                Stepper(
                    String(appLocalized: "Min reps: \(range.min)"),
                    value: Binding(
                        get: { draft.days[dayIndex].exercises[exerciseIndex].repRange.min },
                        set: { newMin in
                            let currentMax = draft.days[dayIndex].exercises[exerciseIndex].repRange
                                .max
                            draft.days[dayIndex].exercises[exerciseIndex].repRange = RepRange(
                                min: newMin,
                                max: max(newMin, currentMax)
                            )
                        }
                    ),
                    in: 1...50
                )
                .editorStepperRow()

                Stepper(
                    String(appLocalized: "Max reps: \(range.max)"),
                    value: Binding(
                        get: { draft.days[dayIndex].exercises[exerciseIndex].repRange.max },
                        set: { newMax in
                            let currentMin = draft.days[dayIndex].exercises[exerciseIndex].repRange
                                .min
                            draft.days[dayIndex].exercises[exerciseIndex].repRange = RepRange(
                                min: min(currentMin, newMax),
                                max: newMax
                            )
                        }
                    ),
                    in: 1...50
                )
                .editorStepperRow()

                RestChoiceRows(
                    inheritedLabel: String(appLocalized: "Default (\(defaultRestText))"),
                    inheritedSeconds: defaultRest,
                    seconds: $draft.days[dayIndex].exercises[exerciseIndex].restSeconds
                )

                if showsNote {
                    LabeledTextField(
                        title: String(appLocalized: "Note (optional)"),
                        placeholder: String(appLocalized: "Shown during the workout"),
                        text: note(exerciseIndex: exerciseIndex),
                        axis: .vertical,
                        lineLimit: 1...4
                    )
                }

                if exerciseIndex < draft.days[dayIndex].exercises.count - 1 {
                    supersetLinkButton(exerciseIndex: exerciseIndex)
                }
            }
        }
        .compactListRow(bottom: !isExpanded)
    }

    /// Links or separates exactly this exercise and the one below it.
    private func supersetLinkButton(exerciseIndex: Int) -> some View {
        let isLinked = draft.days[dayIndex].exercises.isLinkedToNext(exerciseIndex)
        return Button {
            withAnimation { draft.toggleSupersetWithNext(at: exerciseIndex, inDay: dayIndex) }
        } label: {
            Label(
                isLinked
                    ? String(appLocalized: "Split superset")
                    : String(appLocalized: "Superset with next exercise"),
                systemImage: isLinked ? "link.badge.minus" : "link"
            )
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(
                Capsule()
                    .fill(isLinked ? Color.accentColor.opacity(0.16) : Color(.tertiarySystemFill))
            )
        }
        .buttonStyle(.borderless)
    }

    private func exerciseActionsMenu(exerciseIndex: Int) -> some View {
        Menu {
            if exerciseIndex > 0 {
                Button {
                    draft.moveExercise(at: exerciseIndex, later: false, inDay: dayIndex)
                } label: {
                    Label(String(appLocalized: "Move up"), systemImage: "arrow.up")
                }
            }
            if exerciseIndex < draft.days[dayIndex].exercises.count - 1 {
                Button {
                    draft.moveExercise(at: exerciseIndex, later: true, inDay: dayIndex)
                } label: {
                    Label(String(appLocalized: "Move down"), systemImage: "arrow.down")
                }
            }
            Divider()
            Button(role: .destructive) {
                draft.removeExercises(at: IndexSet(integer: exerciseIndex), fromDay: dayIndex)
            } label: {
                Label(String(appLocalized: "Remove exercise"), systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.title3)
                .foregroundStyle(.secondaryText)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(String(appLocalized: "Actions"))
    }

    private func repPresetButtons(exerciseIndex: Int, range: RepRange) -> some View {
        ForEach(RepRange.presets, id: \.self) { preset in
            let active = range == preset
            Button(AppFormatting.formatRepRange(preset)) {
                draft.days[dayIndex].exercises[exerciseIndex].repRange = preset
            }
            .buttonStyle(.bordered)
            .tint(active ? .accentColor : .gray)
            .controlSize(.small)
        }
    }
}

/// An exercise of a day in the editor. Its position would change when exercises are moved, so exercises that are on the
/// day more than once are told apart by their order.
struct PlanEditorExerciseKey: Hashable {
    let dayId: UUID
    let exerciseId: UUID
    let occurrence: Int

    init(day: TrainingDay, index: Int) {
        dayId = day.id
        exerciseId = day.exercises[index].exerciseId
        let id = exerciseId
        occurrence = day.exercises.prefix(index).count { $0.exerciseId == id }
    }
}

/// What is open in the editor. Any number of days and exercises can be open at the same time.
struct PlanEditorOpenItems {
    var details = false
    var dayIds: Set<UUID> = []
    var exercises: Set<PlanEditorExerciseKey> = []
}

extension View {
    /// Room for one stepper. In a stack a stepper only takes the height of its text, so its buttons would overlap the
    /// ones above and below.
    fileprivate func editorStepperRow() -> some View {
        font(.subheadline).frame(minHeight: 44)
    }
}
