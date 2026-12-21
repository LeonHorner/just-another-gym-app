import GymCore
import SwiftUI

/// Creates a new plan or edits an existing plan, always saving edits as a new `PlanVersion`
/// with timestamp and change reason (never mutating past versions).
struct PlanEditorView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let existingPlan: Plan?

    @State private var planName = ""
    @State private var changeReason = ""
    @State private var days: [TrainingDay] = []
    @State private var addExerciseForDayIndex: Int?
    @State private var newDayName = ""
    @State private var showAddDayAlert = false
    @State private var didLoad = false

    var body: some View {
        NavigationStack {
            Form {
                Section(String(localized: "Plan details")) {
                    TextField(String(localized: "Plan name"), text: $planName)
                    TextField(
                        existingPlan == nil
                            ? String(localized: "Initial note (optional)")
                            : String(localized: "Reason for change (saved with version)"),
                        text: $changeReason
                    )
                }

                ForEach(days.indices, id: \.self) { dayIdx in
                    Section {
                        TextField(String(localized: "Day name"), text: $days[dayIdx].name)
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
                        HStack {
                            Text(days[dayIdx].name)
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

                Section {
                    Button {
                        newDayName = ""
                        showAddDayAlert = true
                    } label: {
                        Label(String(localized: "Add training day"), systemImage: "calendar.badge.plus")
                    }
                }
            }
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
                    days = existingPlan.latestVersion?.days ?? [TrainingDay(name: "Day 1")]
                } else {
                    planName = ""
                    days = [TrainingDay(name: "Day 1")]
                }
            }
        }
    }

    private func exerciseEditorRow(dayIndex: Int, exerciseIndex: Int) -> some View {
        let exId = days[dayIndex].exercises[exerciseIndex].exerciseId
        let name = store.snapshot.exercises.first { $0.id == exId }?.name ?? String(localized: "Exercise")
        return VStack(alignment: .leading, spacing: 8) {
            Text(name)
                .font(.subheadline.weight(.semibold))

            HStack(spacing: 12) {
                let setCount = days[dayIndex].exercises[exerciseIndex].sets
                Stepper(
                    String(localized: "\(setCount) sets"),
                    value: $days[dayIndex].exercises[exerciseIndex].sets,
                    in: 1...12
                )
                .font(.caption)
            }

            HStack(spacing: 6) {
                ForEach(RepRange.presets, id: \.self) { preset in
                    let active = days[dayIndex].exercises[exerciseIndex].repRange == preset
                    Button(AppFormatting.formatRepRange(preset)) {
                        days[dayIndex].exercises[exerciseIndex].repRange = preset
                    }
                    .buttonStyle(.bordered)
                    .tint(active ? .accentColor : .gray)
                    .controlSize(.small)
                }

                Spacer()

                Menu {
                    Button(String(localized: "No superset")) {
                        days[dayIndex].exercises[exerciseIndex].supersetGroup = nil
                    }
                    ForEach(1...4, id: \.self) { group in
                        Button(String(localized: "Superset \(group)")) {
                            days[dayIndex].exercises[exerciseIndex].supersetGroup = group
                        }
                    }
                } label: {
                    let group = days[dayIndex].exercises[exerciseIndex].supersetGroup
                    Label(
                        group.map { "S\($0)" } ?? String(localized: "Solo"),
                        systemImage: group != nil ? "link" : "circle"
                    )
                    .font(.caption)
                }
            }

            HStack(spacing: 12) {
                let range = days[dayIndex].exercises[exerciseIndex].repRange
                Stepper(
                    String(localized: "Min \(range.min)"),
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
                .font(.caption)

                Stepper(
                    String(localized: "Max \(range.max)"),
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
                .font(.caption)
            }

            HStack(spacing: 12) {
                Stepper(
                    String(localized: "Rest \(days[dayIndex].exercises[exerciseIndex].restSeconds ?? 90) s"),
                    value: Binding(
                        get: { days[dayIndex].exercises[exerciseIndex].restSeconds ?? 90 },
                        set: { days[dayIndex].exercises[exerciseIndex].restSeconds = $0 }
                    ),
                    in: 0...300,
                    step: 15
                )
                .font(.caption)
            }
        }
        .padding(.vertical, 4)
    }

    private func savePlanVersion() {
        let trimmedName = planName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedReason = changeReason.trimmingCharacters(in: .whitespacesAndNewlines)
        let version = PlanVersion(
            createdAt: store.now(),
            reason: trimmedReason.isEmpty ? (existingPlan == nil ? "Initial plan" : "Updated plan") : trimmedReason,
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
