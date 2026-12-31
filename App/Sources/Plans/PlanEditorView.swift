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
    @State private var dayToRename: TrainingDay?
    @State private var openItems: PlanEditorOpenItems
    @State private var confirmDeletePlan = false

    /// `openItems` is what is open at the start; by default everything of a new plan or a plan with a single day.
    init(existingPlan: Plan?, openItems: PlanEditorOpenItems? = nil) {
        self.existingPlan = existingPlan
        let original = PlanDraft(plan: existingPlan, firstDayName: String(appLocalized: "Day 1"))
        self.original = original
        _draft = State(initialValue: original)
        _openItems = State(
            initialValue: openItems
                ?? PlanEditorOpenItems(
                    details: existingPlan == nil,
                    dayIds: original.days.count == 1 ? Set(original.days.map(\.id)) : []
                )
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                detailsSection

                // Follows the draft, so that gaps show before the plan is saved.
                PlanMusclesRow(days: draft.days)

                Section {
                    ForEach(Array(draft.days.enumerated()), id: \.element.id) { dayIdx, day in
                        dayRow(dayIdx, day: day)
                        if openItems.dayIds.contains(day.id) {
                            exerciseRows(dayIdx, day: day)
                        }
                    }
                } header: {
                    HStack {
                        Text(String(appLocalized: "Training days"))
                        Spacer()
                        Button {
                            newDayName = ""
                            showAddDayAlert = true
                        } label: {
                            Label(String(appLocalized: "Day"), systemImage: "plus")
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel(String(appLocalized: "Add training day"))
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
                        let day = TrainingDay(name: trimmed)
                        withAnimation {
                            draft.days.append(day)
                            openItems.dayIds.insert(day.id)
                        }
                    }
                    newDayName = ""
                }
            }
            .alert(
                String(appLocalized: "Rename day"),
                isPresented: Binding(
                    get: { dayToRename != nil },
                    set: { if !$0 { dayToRename = nil } }
                ),
                presenting: dayToRename
            ) { day in
                TextField(String(appLocalized: "Day name (e.g., Push, Legs)"), text: $newDayName)
                Button(String(appLocalized: "Cancel"), role: .cancel) {}
                Button(String(appLocalized: "Rename")) {
                    draft.renameDay(id: day.id, to: newDayName)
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
                    // A new exercise usually needs its sets and repetitions adjusted.
                    let day = draft.days[wrapper.index]
                    openItems.exercises.insert(
                        PlanEditorExerciseKey(day: day, index: day.exercises.count - 1)
                    )
                }
            }
        }
        // Also while the page with the muscles covers the form.
        .interactiveDismissDisabled(draft.hasChanges(from: original))
    }

    // MARK: - Plan details

    private var detailsSection: some View {
        Section {
            ExpandableRowButton(
                title: draft.name.isEmpty ? String(appLocalized: "Plan details") : draft.name,
                summary: existingPlan == nil
                    ? String(appLocalized: "Name, note, duration")
                    : String(appLocalized: "Name, reason for change, duration"),
                isExpanded: openItems.details
            ) {
                openItems.details.toggle()
            }
            .compactListRow()
            if openItems.details {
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
                Picker(String(appLocalized: "Plan duration"), selection: $draft.durationCycles) {
                    Text(AppFormatting.formatPlanDuration(nil)).tag(Int?.none)
                    ForEach(
                        1...max(Self.maxDurationCycles, draft.durationCycles ?? 0),
                        id: \.self
                    ) { cycles in
                        Text(AppFormatting.formatPlanDuration(cycles)).tag(Int?.some(cycles))
                    }
                }
            }
        } footer: {
            if openItems.details {
                Text(
                    String(
                        appLocalized: "A cycle ends once every training day is trained or skipped."
                    )
                )
            }
        }
    }

    // MARK: - Days

    private func dayRow(_ dayIdx: Int, day: TrainingDay) -> some View {
        let isExpanded = openItems.dayIds.contains(day.id)
        return HStack(spacing: 4) {
            ExpandableRowButton(
                title: day.name,
                summary: AppFormatting.formatDaySummary(day.exercises),
                isExpanded: isExpanded
            ) {
                if isExpanded {
                    openItems.dayIds.remove(day.id)
                } else {
                    openItems.dayIds.insert(day.id)
                }
            }
            .accessibilityAddTraits(.isHeader)
            dayActionsMenu(dayIdx, day: day)
        }
        .compactListRow()
    }

    @ViewBuilder
    private func exerciseRows(_ dayIdx: Int, day: TrainingDay) -> some View {
        PlanMusclesRow(days: draft.days, day: day)
            .padding(.leading, 12)

        ForEach(day.exercises.indices, id: \.self) { exIdx in
            exerciseEditorRow(dayIndex: dayIdx, exerciseIndex: exIdx)
                .padding(.leading, 12)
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
        .padding(.leading, 12)
    }

    private func dayActionsMenu(_ dayIdx: Int, day: TrainingDay) -> some View {
        Menu {
            Button {
                newDayName = day.name
                dayToRename = day
            } label: {
                Label(String(appLocalized: "Rename"), systemImage: "pencil")
            }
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
            // A plan keeps at least one day.
            if draft.days.count > 1 {
                Divider()
                Button(role: .destructive) {
                    withAnimation { draft.removeDay(at: dayIdx) }
                } label: {
                    Label(String(appLocalized: "Remove day"), systemImage: "trash")
                }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.title3)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("\(String(appLocalized: "Actions")), \(day.name)")
    }

    // MARK: - Exercises

    private func exerciseEditorRow(dayIndex: Int, exerciseIndex: Int) -> some View {
        let exId = draft.days[dayIndex].exercises[exerciseIndex].exerciseId
        let exerciseName =
            store.snapshot.exercises.first { $0.id == exId }?.name
            ?? String(appLocalized: "Exercise")
        let label = draft.days[dayIndex].exercises.supersetLabels[exerciseIndex]
        let key = PlanEditorExerciseKey(day: draft.days[dayIndex], index: exerciseIndex)
        let isExpanded = openItems.exercises.contains(key)
        let warmUpCount = draft.days[dayIndex].exercises[exerciseIndex].warmUpSets
        let setCount = draft.days[dayIndex].exercises[exerciseIndex].sets
        let range = draft.days[dayIndex].exercises[exerciseIndex].repRange
        let rest = draft.days[dayIndex].exercises[exerciseIndex].restSeconds ?? 90

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                ExpandableRowButton(
                    title: "\(label). \(exerciseName)",
                    summary: AppFormatting.formatPlanExercise(
                        draft.days[dayIndex].exercises[exerciseIndex]
                    ),
                    isExpanded: isExpanded,
                    titleFont: .subheadline.weight(.medium)
                ) {
                    if isExpanded {
                        openItems.exercises.remove(key)
                    } else {
                        openItems.exercises.insert(key)
                    }
                } accessory: {
                    if label.last?.isLetter == true {
                        SupersetIcon()
                    }
                }
                exerciseActionsMenu(dayIndex: dayIndex, exerciseIndex: exerciseIndex)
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
                        repPresetButtons(
                            dayIndex: dayIndex,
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
        }
        .compactListRow(bottom: !isExpanded)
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
        .buttonStyle(.borderless)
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
