import GymCore
import SwiftUI

/// Creates a new plan or edits an existing plan, always saving edits as a new `PlanVersion`
/// with timestamp and change reason (never mutating past versions).
struct PlanEditorView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let existingPlan: Plan?

    @State private var planName = ""
    @State private var changeReason = ""
    @State private var days: [TrainingDay] = []
    @State private var addExerciseForDayIndex: Int?
    @State private var newDayName = ""
    @State private var showAddDayAlert = false
    @State private var confirmDeletePlan = false
    @State private var didLoad = false

    var body: some View {
        NavigationStack {
            Form {
                Section(String(localized: "Plan details")) {
                    LabeledTextField(
                        title: String(localized: "Plan name"),
                        placeholder: String(localized: "e.g., Push / Pull / Legs"),
                        text: $planName
                    )
                    LabeledTextField(
                        title: existingPlan == nil
                            ? String(localized: "Note (optional)")
                            : String(localized: "Reason for change"),
                        placeholder: existingPlan == nil
                            ? String(localized: "Initial note (optional)")
                            : String(localized: "Saved with this plan version"),
                        text: $changeReason
                    )
                }

                ForEach(days.indices, id: \.self) { dayIdx in
                    Section {
                        LabeledTextField(
                            title: String(localized: "Day name"),
                            placeholder: String(localized: "e.g., Push, Legs"),
                            text: $days[dayIdx].name
                        )
                        .font(.headline)

                        ForEach(days[dayIdx].exercises.indices, id: \.self) { exIdx in
                            exerciseEditorRow(dayIndex: dayIdx, exerciseIndex: exIdx)
                        }
                        .onDelete { offsets in
                            days[dayIdx].exercises.remove(atOffsets: offsets)
                        }
                        .onMove { source, destination in
                            days[dayIdx].exercises.move(fromOffsets: source, toOffset: destination)
                        }

                        Button {
                            addExerciseForDayIndex = dayIdx
                        } label: {
                            Label(String(localized: "Add exercise"), systemImage: "plus.circle")
                        }
                    } header: {
                        let headerTitle = days[dayIdx].name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? String(localized: "Day \(dayIdx + 1)")
                            : days[dayIdx].name
                        if dynamicTypeSize.isAccessibilitySize {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(headerTitle)
                                if days.count > 1 {
                                    Button(String(localized: "Remove day"), role: .destructive) {
                                        days.remove(at: dayIdx)
                                    }
                                    .font(.caption)
                                }
                            }
                        } else {
                            HStack {
                                Text(headerTitle)
                                Spacer()
                                if days.count > 1 {
                                    Button(String(localized: "Remove day"), role: .destructive) {
                                        days.remove(at: dayIdx)
                                    }
                                    .font(.caption)
                                }
                            }
                        }
                    }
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
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Save version")) {
                        savePlanVersion()
                    }
                    .disabled(planName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || days.isEmpty)
                }
            }
            .alert(String(localized: "New training day"), isPresented: $showAddDayAlert) {
                TextField(String(localized: "Day name (e.g., Push, Legs)"), text: $newDayName)
                Button(String(localized: "Cancel"), role: .cancel) { newDayName = "" }
                Button(String(localized: "Add")) {
                    let trimmed = newDayName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        days.append(TrainingDay(name: trimmed))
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
                    guard days.indices.contains(wrapper.index) else { return }
                    days[wrapper.index].exercises.append(
                        PlanExercise(
                            exerciseId: exerciseId,
                            sets: 3,
                            repRange: .hypertrophy,
                            restSeconds: 90
                        )
                    )
                }
            }
            .onAppear {
                guard !didLoad else { return }
                didLoad = true
                if let existingPlan {
                    planName = existingPlan.name
                    days = existingPlan.latestVersion?.days ?? [TrainingDay(name: String(localized: "Day 1"))]
                } else {
                    planName = ""
                    days = [TrainingDay(name: String(localized: "Day 1"))]
                }
            }
        }
    }

    private func exerciseEditorRow(dayIndex: Int, exerciseIndex: Int) -> some View {
        let exId = days[dayIndex].exercises[exerciseIndex].exerciseId
        let name = store.snapshot.exercises.first { $0.id == exId }?.name ?? String(localized: "Exercise")
        let setCount = days[dayIndex].exercises[exerciseIndex].sets
        let range = days[dayIndex].exercises[exerciseIndex].repRange
        let rest = days[dayIndex].exercises[exerciseIndex].restSeconds ?? 90
        let group = days[dayIndex].exercises[exerciseIndex].supersetGroup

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
                value: $days[dayIndex].exercises[exerciseIndex].sets,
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
                    get: { days[dayIndex].exercises[exerciseIndex].repRange.min },
                    set: { newMin in
                        let currentMax = days[dayIndex].exercises[exerciseIndex].repRange.max
                        days[dayIndex].exercises[exerciseIndex].repRange = RepRange(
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
                    get: { days[dayIndex].exercises[exerciseIndex].repRange.max },
                    set: { newMax in
                        let currentMin = days[dayIndex].exercises[exerciseIndex].repRange.min
                        days[dayIndex].exercises[exerciseIndex].repRange = RepRange(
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
                    get: { days[dayIndex].exercises[exerciseIndex].restSeconds ?? 90 },
                    set: { days[dayIndex].exercises[exerciseIndex].restSeconds = $0 }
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
            Button(String(localized: "No superset")) {
                days[dayIndex].exercises[exerciseIndex].supersetGroup = nil
            }
            ForEach(1...4, id: \.self) { g in
                Button(String(localized: "Superset \(g)")) {
                    days[dayIndex].exercises[exerciseIndex].supersetGroup = g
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
                    days[dayIndex].exercises.swapAt(exerciseIndex, exerciseIndex - 1)
                } label: {
                    Label(String(localized: "Move up"), systemImage: "arrow.up")
                }
            }
            if exerciseIndex < days[dayIndex].exercises.count - 1 {
                Button {
                    days[dayIndex].exercises.swapAt(exerciseIndex, exerciseIndex + 1)
                } label: {
                    Label(String(localized: "Move down"), systemImage: "arrow.down")
                }
            }
            Divider()
            Button(role: .destructive) {
                days[dayIndex].exercises.remove(at: exerciseIndex)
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
                days[dayIndex].exercises[exerciseIndex].repRange = preset
            }
            .buttonStyle(.bordered)
            .tint(active ? .accentColor : .gray)
            .controlSize(.small)
        }
    }

    private func savePlanVersion() {
        let trimmedName = planName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedReason = changeReason.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackReason = existingPlan == nil
            ? String(localized: "Initial plan")
            : String(localized: "Updated plan")
        let version = PlanVersion(
            createdAt: store.now(),
            reason: trimmedReason.isEmpty ? fallbackReason : trimmedReason,
            days: days
        )
        if let existingPlan {
            store.appendPlanVersion(version, toPlan: existingPlan.id, newName: trimmedName)
        } else {
            let created = store.createPlan(name: trimmedName, initialVersion: version)
            store.setActivePlan(created.id)
        }
        dismiss()
    }
}

private struct DayIndexWrapper: Identifiable {
    let index: Int
    var id: Int { index }
}
