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
        let original = PlanDraft(plan: existingPlan, firstDayName: String(localized: "Day 1"))
        self.original = original
        _draft = State(initialValue: original)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(String(localized: "Plan details")) {
                    LabeledTextField(
                        title: String(localized: "Plan name"),
                        placeholder: String(localized: "e.g., Push / Pull / Legs"),
                        text: $draft.name
                    )
                    LabeledTextField(
                        title: existingPlan == nil
                            ? String(localized: "Note (optional)")
                            : String(localized: "Reason for change"),
                        placeholder: existingPlan == nil
                            ? String(localized: "Initial note (optional)")
                            : String(localized: "Saved with this plan version"),
                        text: $draft.reason
                    )
                }

                Section {
                    Picker(String(localized: "Plan duration"), selection: $draft.durationCycles) {
                        Text(AppFormatting.formatPlanDuration(nil)).tag(Int?.none)
                        ForEach(1...max(Self.maxDurationCycles, draft.durationCycles ?? 0), id: \.self) { cycles in
                            Text(AppFormatting.formatPlanDuration(cycles)).tag(Int?.some(cycles))
                        }
                    }
                } footer: {
                    Text(String(localized: "A cycle ends once every training day is trained or skipped."))
                }

                ForEach(Array(draft.days.enumerated()), id: \.element.id) { dayIdx, day in
                    daySection(dayIdx, day: day)
                }

                Section {
                    Button {
                        newDayName = ""
                        showAddDayAlert = true
                    } label: {
                        Label(String(localized: "Add training day"), systemImage: "calendar.badge.plus")
                    }
                }

                if existingPlan != nil {
                    Section {
                        Button(role: .destructive) {
                            confirmDeletePlan = true
                        } label: {
                            Label(String(localized: "Delete plan"), systemImage: "trash")
                        }
                    }
                }
            }
            .dismissibleKeyboard()
            .navigationTitle(existingPlan == nil ? String(localized: "New plan") : String(localized: "Edit plan"))
            .confirmsDiscardingChanges(draft.hasChanges(from: original)) { dismiss() }
            .safeAreaInset(edge: .bottom) {
                if draft.canUndoRemoval {
                    UndoBanner(
                        message: draft.removedDay ? String(localized: "Day removed") : String(localized: "Exercise removed")
                    ) {
                        draft.undoRemoval()
                    } onDismiss: {
                        draft.dismissUndo()
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Save version")) {
                        savePlanVersion()
                    }
                    .disabled(!draft.isValid)
                }
            }
            .alert(String(localized: "New training day"), isPresented: $showAddDayAlert) {
                TextField(String(localized: "Day name (e.g., Push, Legs)"), text: $newDayName)
                Button(String(localized: "Cancel"), role: .cancel) { newDayName = "" }
                Button(String(localized: "Add")) {
                    let trimmed = newDayName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        draft.days.append(TrainingDay(name: trimmed))
                    }
                    newDayName = ""
                }
            }
            .confirmationDialog(
                String(localized: "Delete this plan?"),
                isPresented: $confirmDeletePlan,
                titleVisibility: .visible
            ) {
                Button(String(localized: "Delete plan"), role: .destructive) {
                    if let existingPlan {
                        store.deletePlan(id: existingPlan.id)
                    }
                    dismiss()
                }
                Button(String(localized: "Cancel"), role: .cancel) {}
            } message: {
                Text(String(localized: "Logged workouts and exercises stay intact."))
            }
            .sheet(item: Binding(
                get: { addExerciseForDayIndex.map(DayIndexWrapper.init) },
                set: { if $0 == nil { addExerciseForDayIndex = nil } }
            )) { wrapper in
                AddExerciseSheet { exerciseId in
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
                title: String(localized: "Day name"),
                placeholder: String(localized: "e.g., Push, Legs"),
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
                draft.days[dayIdx].exercises.move(fromOffsets: source, toOffset: destination)
            }

            Button {
                addExerciseForDayIndex = dayIdx
            } label: {
                Label(String(localized: "Add exercise"), systemImage: "plus.circle")
            }
        } header: {
            HStack {
                Text(
                    day.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? String(localized: "Day \(dayIdx + 1)")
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
                    Label(String(localized: "Move up"), systemImage: "arrow.up")
                }
            }
            if dayIdx < draft.days.count - 1 {
                Button {
                    withAnimation { draft.moveDay(at: dayIdx, by: 1) }
                } label: {
                    Label(String(localized: "Move down"), systemImage: "arrow.down")
                }
            }
            Divider()
            Button(role: .destructive) {
                withAnimation { draft.removeDay(at: dayIdx) }
            } label: {
                Label(String(localized: "Remove day"), systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.title3)
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel("\(String(localized: "Actions")), \(name)")
    }

    // MARK: - Exercises

    private func exerciseEditorRow(dayIndex: Int, exerciseIndex: Int) -> some View {
        let exId = draft.days[dayIndex].exercises[exerciseIndex].exerciseId
        let name = store.snapshot.exercises.first { $0.id == exId }?.name ?? String(localized: "Exercise")
        let setCount = draft.days[dayIndex].exercises[exerciseIndex].sets
        let range = draft.days[dayIndex].exercises[exerciseIndex].repRange
        let rest = draft.days[dayIndex].exercises[exerciseIndex].restSeconds ?? 90
        let group = draft.days[dayIndex].exercises[exerciseIndex].supersetGroup

        return VStack(alignment: .leading, spacing: 10) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) {
                    Text(name)
                        .font(.headline)
                    HStack(spacing: 8) {
                        supersetMenu(dayIndex: dayIndex, exerciseIndex: exerciseIndex, group: group)
                        Spacer()
                        exerciseActionsMenu(dayIndex: dayIndex, exerciseIndex: exerciseIndex)
                    }
                }
            } else {
                HStack(alignment: .center, spacing: 8) {
                    Text(name)
                        .font(.headline)
                        .lineLimit(2)
                    Spacer()
                    supersetMenu(dayIndex: dayIndex, exerciseIndex: exerciseIndex, group: group)
                    exerciseActionsMenu(dayIndex: dayIndex, exerciseIndex: exerciseIndex)
                }
            }

            Stepper(
                String(localized: "Sets: \(setCount)"),
                value: $draft.days[dayIndex].exercises[exerciseIndex].sets,
                in: 1...12
            )
            .font(.subheadline)

            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) {
                    Text(String(localized: "Reps"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            repPresetButtons(dayIndex: dayIndex, exerciseIndex: exerciseIndex, range: range)
                        }
                    }
                }
            } else {
                HStack(spacing: 8) {
                    Text(String(localized: "Reps"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    repPresetButtons(dayIndex: dayIndex, exerciseIndex: exerciseIndex, range: range)
                }
            }

            Stepper(
                String(localized: "Min reps: \(range.min)"),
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
            .font(.subheadline)

            Stepper(
                String(localized: "Max reps: \(range.max)"),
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
            .font(.subheadline)

            Stepper(
                String(localized: "Rest: \(rest) s"),
                value: Binding(
                    get: { draft.days[dayIndex].exercises[exerciseIndex].restSeconds ?? 90 },
                    set: { draft.days[dayIndex].exercises[exerciseIndex].restSeconds = $0 }
                ),
                in: 0...300,
                step: 15
            )
            .font(.subheadline)
        }
        .padding(.vertical, 6)
    }

    private func supersetMenu(dayIndex: Int, exerciseIndex: Int, group: Int?) -> some View {
        Menu {
            Section(String(localized: "Exercises of a day with the same number are done in alternation.")) {
                Button(String(localized: "No superset")) {
                    draft.days[dayIndex].exercises[exerciseIndex].supersetGroup = nil
                }
                ForEach(1...4, id: \.self) { g in
                    Button(String(localized: "Superset \(g)")) {
                        draft.days[dayIndex].exercises[exerciseIndex].supersetGroup = g
                    }
                }
            }
        } label: {
            Label(
                group.map { "S\($0)" } ?? String(localized: "Solo"),
                systemImage: "link"
            )
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(group != nil ? Color.accentColor.opacity(0.16) : Color(.tertiarySystemFill))
            )
            .foregroundStyle(group != nil ? Color.accentColor : Color.secondary)
        }
        .accessibilityLabel(String(localized: "Superset"))
    }

    private func exerciseActionsMenu(dayIndex: Int, exerciseIndex: Int) -> some View {
        Menu {
            if exerciseIndex > 0 {
                Button {
                    draft.days[dayIndex].exercises.swapAt(exerciseIndex, exerciseIndex - 1)
                } label: {
                    Label(String(localized: "Move up"), systemImage: "arrow.up")
                }
            }
            if exerciseIndex < draft.days[dayIndex].exercises.count - 1 {
                Button {
                    draft.days[dayIndex].exercises.swapAt(exerciseIndex, exerciseIndex + 1)
                } label: {
                    Label(String(localized: "Move down"), systemImage: "arrow.down")
                }
            }
            Divider()
            Button(role: .destructive) {
                draft.removeExercises(at: IndexSet(integer: exerciseIndex), fromDay: dayIndex)
            } label: {
                Label(String(localized: "Remove exercise"), systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.title3)
                .foregroundStyle(.secondary)
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel(String(localized: "Actions"))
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
            reasonFallback: existingPlan == nil ? String(localized: "Initial plan") : String(localized: "Updated plan"),
            dayFallback: { String(localized: "Day \($0 + 1)") }
        )
        if let existingPlan {
            store.appendPlanVersion(version, toPlan: existingPlan.id, newName: name)
            store.setPlanDuration(draft.durationCycles, ofPlan: existingPlan.id)
        } else {
            let created = store.createPlan(name: name, initialVersion: version, durationCycles: draft.durationCycles)
            store.setActivePlan(created.id)
        }
        dismiss()
    }
}

private struct DayIndexWrapper: Identifiable {
    let index: Int
    var id: Int { index }
}
