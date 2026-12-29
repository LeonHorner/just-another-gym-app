import GymCore
import SwiftUI

/// Creates a new plan or edits an existing plan, always saving edits as a new `PlanVersion`
/// with timestamp and change reason (never mutating past versions).
struct PlanEditorView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Longest duration offered; an imported plan can have a longer one.
    private static let maxDurationCycles = 52

    let existingPlan: Plan?

    private let original: PlanDraft
    @State private var draft: PlanDraft
    @State private var addExerciseForDayIndex: Int?
    @State private var newDayName = ""
    @State private var showAddDayAlert = false
    @State private var confirmDeletePlan = false

    init(existingPlan: Plan?) {
        self.existingPlan = existingPlan
        let original = PlanDraft(plan: existingPlan, firstDayName: String(appLocalized: "Day 1"))
        self.original = original
        _draft = State(initialValue: original)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(String(appLocalized: "Plan details")) {
                    LabeledTextField(
                        title: String(appLocalized: "Plan name"),
                        placeholder: String(appLocalized: "e.g., Push / Pull / Legs"),
                        text: $draft.name
                    )
                    LabeledTextField(
                        title: existingPlan == nil
                            ? String(appLocalized: "Note (optional)")
                            : String(appLocalized: "Reason for change"),
                        placeholder: existingPlan == nil
                            ? String(appLocalized: "Initial note (optional)")
                            : String(appLocalized: "Saved with this plan version"),
                        text: $draft.reason
                    )
                }

                Section {
                    Picker(String(appLocalized: "Plan duration"), selection: $draft.durationCycles)
                    {
                        Text(AppFormatting.formatPlanDuration(nil)).tag(Int?.none)
                        ForEach(
                            1...max(Self.maxDurationCycles, draft.durationCycles ?? 0),
                            id: \.self
                        ) { cycles in
                            Text(AppFormatting.formatPlanDuration(cycles)).tag(Int?.some(cycles))
                        }
                    }
                } footer: {
                    Text(
                        String(
                            appLocalized:
                                "A cycle ends once every training day is trained or skipped."
                        )
                    )
                }

                ForEach(Array(draft.days.enumerated()), id: \.element.id) { dayIdx, day in
                    daySection(dayIdx, day: day)
                }

                Section {
                    Button {
                        newDayName = ""
                        showAddDayAlert = true
                    } label: {
                        Label(
                            String(appLocalized: "Add training day"),
                            systemImage: "calendar.badge.plus"
                        )
                    }
                }

                if existingPlan != nil {
                    Section {
                        Button(role: .destructive) {
                            confirmDeletePlan = true
                        } label: {
                            Label(String(appLocalized: "Delete plan"), systemImage: "trash")
                        }
                    }
                }
            }
            .dismissibleKeyboard()
            .navigationTitle(
                existingPlan == nil
                    ? String(appLocalized: "New plan") : String(appLocalized: "Edit plan")
            )
            .confirmsDiscardingChanges(draft.hasChanges(from: original)) { dismiss() }
            .safeAreaInset(edge: .bottom) {
                if draft.canUndoRemoval {
                    UndoBanner(
                        message: draft.removedDay
                            ? String(appLocalized: "Day removed")
                            : String(appLocalized: "Exercise removed")
                    ) {
                        draft.undoRemoval()
                    } onDismiss: {
                        draft.dismissUndo()
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(appLocalized: "Save version")) {
                        savePlanVersion()
                    }
                    .disabled(!draft.isValid)
                }
            }
            .alert(String(appLocalized: "New training day"), isPresented: $showAddDayAlert) {
                TextField(String(appLocalized: "Day name (e.g., Push, Legs)"), text: $newDayName)
                Button(String(appLocalized: "Cancel"), role: .cancel) { newDayName = "" }
                Button(String(appLocalized: "Add")) {
                    let trimmed = newDayName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        draft.days.append(TrainingDay(name: trimmed))
                    }
                    newDayName = ""
                }
            }
            .confirmationDialog(
                String(appLocalized: "Delete this plan?"),
                isPresented: $confirmDeletePlan,
                titleVisibility: .visible
            ) {
                Button(String(appLocalized: "Delete plan"), role: .destructive) {
                    if let existingPlan {
                        store.deletePlan(id: existingPlan.id)
                    }
                    dismiss()
                }
                Button(String(appLocalized: "Cancel"), role: .cancel) {}
            } message: {
                Text(String(appLocalized: "Logged workouts and exercises stay intact."))
            }
            .sheet(
                item: Binding(
                    get: { addExerciseForDayIndex.map(DayIndexWrapper.init) },
                    set: { if $0 == nil { addExerciseForDayIndex = nil } }
                )
            ) { wrapper in
                AddExerciseSheet(gymId: store.lastSelectedGymId) { exerciseId in
                    guard draft.days.indices.contains(wrapper.index) else { return }
                    draft.days[wrapper.index].exercises.append(
                        PlanExercise(
                            exerciseId: exerciseId,
                            sets: 3,
                            repRange: .hypertrophy,
                            restSeconds: 90
                        )
                    )
                }
            }
        }
    }

    // MARK: - Days

    private func daySection(_ dayIdx: Int, day: TrainingDay) -> some View {
        Section {
            LabeledTextField(
                title: String(appLocalized: "Day name"),
                placeholder: String(appLocalized: "e.g., Push, Legs"),
                text: dayNameBinding(day)
            )
            .font(.headline)

            ForEach(day.exercises.indices, id: \.self) { exIdx in
                exerciseEditorRow(dayIndex: dayIdx, exerciseIndex: exIdx)
            }
            .onDelete { offsets in
                draft.removeExercises(at: offsets, fromDay: dayIdx)
            }
            .onMove { source, destination in
                draft.moveExercise(from: source, to: destination, inDay: dayIdx)
            }

            Button {
                addExerciseForDayIndex = dayIdx
            } label: {
                Label(String(appLocalized: "Add exercise"), systemImage: "plus.circle")
            }
        } header: {
            HStack {
                Text(
                    day.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? String(appLocalized: "Day \(dayIdx + 1)")
                        : day.name
                )
                Spacer()
                if draft.days.count > 1 {
                    dayActionsMenu(dayIdx, name: day.name)
                }
            }
        }
    }

    /// Finds the day by its id, because a text field can still write its value after its day was moved or removed.
    private func dayNameBinding(_ day: TrainingDay) -> Binding<String> {
        Binding(
            get: { draft.days.first { $0.id == day.id }?.name ?? "" },
            set: { name in
                guard let index = draft.days.firstIndex(where: { $0.id == day.id }) else { return }
                draft.days[index].name = name
            }
        )
    }

    private func dayActionsMenu(_ dayIdx: Int, name: String) -> some View {
        Menu {
            if dayIdx > 0 {
                Button {
                    withAnimation { draft.moveDay(at: dayIdx, by: -1) }
                } label: {
                    Label(String(appLocalized: "Move up"), systemImage: "arrow.up")
                }
            }
            if dayIdx < draft.days.count - 1 {
                Button {
                    withAnimation { draft.moveDay(at: dayIdx, by: 1) }
                } label: {
                    Label(String(appLocalized: "Move down"), systemImage: "arrow.down")
                }
            }
            Divider()
            Button(role: .destructive) {
                withAnimation { draft.removeDay(at: dayIdx) }
            } label: {
                Label(String(appLocalized: "Remove day"), systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.title3)
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel("\(String(appLocalized: "Actions")), \(name)")
    }

    // MARK: - Exercises

    private func exerciseEditorRow(dayIndex: Int, exerciseIndex: Int) -> some View {
        let exId = draft.days[dayIndex].exercises[exerciseIndex].exerciseId
        let exerciseName =
            store.snapshot.exercises.first { $0.id == exId }?.name
            ?? String(appLocalized: "Exercise")
        let name =
            "\(draft.days[dayIndex].exercises.supersetLabels[exerciseIndex]). \(exerciseName)"
        let warmUpCount = draft.days[dayIndex].exercises[exerciseIndex].warmUpSets
        let setCount = draft.days[dayIndex].exercises[exerciseIndex].sets
        let range = draft.days[dayIndex].exercises[exerciseIndex].repRange
        let rest = draft.days[dayIndex].exercises[exerciseIndex].restSeconds ?? 90

        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 8) {
                Text(name)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                exerciseActionsMenu(dayIndex: dayIndex, exerciseIndex: exerciseIndex)
            }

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
                                dayIndex: dayIndex,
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
                    repPresetButtons(dayIndex: dayIndex, exerciseIndex: exerciseIndex, range: range)
                }
            }

            Stepper(
                String(appLocalized: "Min reps: \(range.min)"),
                value: Binding(
                    get: { draft.days[dayIndex].exercises[exerciseIndex].repRange.min },
                    set: { newMin in
                        let currentMax = draft.days[dayIndex].exercises[exerciseIndex].repRange.max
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
                        let currentMin = draft.days[dayIndex].exercises[exerciseIndex].repRange.min
                        draft.days[dayIndex].exercises[exerciseIndex].repRange = RepRange(
                            min: min(currentMin, newMax),
                            max: newMax
                        )
                    }
                ),
                in: 1...50
            )
            .editorStepperRow()

            Stepper(
                String(appLocalized: "Rest: \(rest) s"),
                value: Binding(
                    get: { draft.days[dayIndex].exercises[exerciseIndex].restSeconds ?? 90 },
                    set: { draft.days[dayIndex].exercises[exerciseIndex].restSeconds = $0 }
                ),
                in: 0...300,
                step: 15
            )
            .editorStepperRow()

            if exerciseIndex < draft.days[dayIndex].exercises.count - 1 {
                supersetLinkButton(dayIndex: dayIndex, exerciseIndex: exerciseIndex)
            }
        }
        .padding(.vertical, 6)
    }

    /// Links or separates exactly this exercise and the one below it.
    private func supersetLinkButton(dayIndex: Int, exerciseIndex: Int) -> some View {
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

    private func exerciseActionsMenu(dayIndex: Int, exerciseIndex: Int) -> some View {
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
        .accessibilityLabel(String(appLocalized: "Actions"))
    }

    private func repPresetButtons(dayIndex: Int, exerciseIndex: Int, range: RepRange) -> some View {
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

    private func savePlanVersion() {
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let version = draft.version(
            createdAt: store.now(),
            reasonFallback: existingPlan == nil
                ? String(appLocalized: "Initial plan") : String(appLocalized: "Updated plan"),
            dayFallback: { String(appLocalized: "Day \($0 + 1)") }
        )
        if let existingPlan {
            if draft.needsNewVersion(comparedTo: original) {
                store.appendPlanVersion(version, toPlan: existingPlan.id, newName: name)
            }
            store.setPlanDuration(draft.durationCycles, ofPlan: existingPlan.id)
        } else {
            let created = store.createPlan(
                name: name,
                initialVersion: version,
                durationCycles: draft.durationCycles
            )
            store.setActivePlan(created.id)
        }
        dismiss()
    }
}

private struct DayIndexWrapper: Identifiable {
    let index: Int
    var id: Int { index }
}

extension View {
    /// Room for one stepper. In a stack a stepper only takes the height of its text, so its buttons would overlap the
    /// ones above and below.
    fileprivate func editorStepperRow() -> some View {
        font(.subheadline).frame(minHeight: 44)
    }
}
