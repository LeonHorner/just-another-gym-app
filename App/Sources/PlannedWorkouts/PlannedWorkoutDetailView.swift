import GymCore
import SwiftUI

/// Page of a planned single workout with everything that is planned for it.
struct PlannedWorkoutDetailView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.startPlannedWorkout) private var start
    @Environment(\.runningPlannedWorkoutId) private var runningId

    let workoutId: UUID
    @State private var editedWorkout: PlannedWorkout?
    @State private var confirmsDeletion = false

    private var workout: PlannedWorkout? {
        store.snapshot.plannedWorkouts.first { $0.id == workoutId }
    }

    var body: some View {
        Group {
            if let workout {
                content(workout)
            }
        }
        .navigationTitle(workout?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let workout {
                ToolbarItemGroup(placement: .primaryAction) {
                    if !workout.isCompleted {
                        Button {
                            editedWorkout = workout
                        } label: {
                            Label(String(appLocalized: "Edit workout"), systemImage: "pencil")
                        }
                    }
                    Menu {
                        Button {
                            editedWorkout = workout.duplicated(createdAt: store.now())
                        } label: {
                            Label(
                                String(appLocalized: "Duplicate"),
                                systemImage: "plus.square.on.square"
                            )
                        }
                        Button(role: .destructive) {
                            confirmsDeletion = true
                        } label: {
                            Label(String(appLocalized: "Delete workout"), systemImage: "trash")
                        }
                    } label: {
                        Label(String(appLocalized: "Actions"), systemImage: "ellipsis.circle")
                    }
                }
            }
        }
        .sheet(item: $editedWorkout) { workout in
            PlannedWorkoutEditorView(workout: workout)
        }
        .confirmationDialog(
            String(appLocalized: "Delete this planned workout?"),
            isPresented: $confirmsDeletion,
            titleVisibility: .visible
        ) {
            Button(String(appLocalized: "Delete workout"), role: .destructive) {
                store.deletePlannedWorkout(id: workoutId)
                dismiss()
            }
            Button(String(appLocalized: "Cancel"), role: .cancel) {}
        } message: {
            Text(String(appLocalized: "Logged workouts and exercises stay intact."))
        }
    }

    private func content(_ workout: PlannedWorkout) -> some View {
        List {
            Section {
                if workout.isCompleted {
                    PlannedWorkoutCompletedLabel(workout: workout)
                } else {
                    LabeledContent(
                        String(appLocalized: "Date"),
                        value: workout.day.map {
                            AppFormatting.formatPlannedDay($0, now: store.now())
                        } ?? String(appLocalized: "Without a date")
                    )
                }
                if let gym = store.snapshot.gyms.first(where: { $0.id == workout.gymId }) {
                    LabeledContent(String(appLocalized: "Gym"), value: gym.name)
                }
                if let note = workout.note {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(appLocalized: "Note"))
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                        Text(note)
                    }
                    .accessibilityElement(children: .combine)
                }
            }

            Section {
                mainButton(workout)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            } footer: {
                if !workout.isCompleted {
                    Text(String(appLocalized: "Your training cycle stays unchanged."))
                }
            }

            Section(String(appLocalized: "Exercises")) {
                PlannedExerciseRows(exercises: workout.exercises)
            }
        }
    }

    @ViewBuilder
    private func mainButton(_ workout: PlannedWorkout) -> some View {
        if workout.isCompleted {
            Button {
                editedWorkout = workout.duplicated(createdAt: store.now())
            } label: {
                Label(String(appLocalized: "Plan again"), systemImage: "calendar.badge.plus")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.bordered)
        } else if runningId == workout.id {
            PlanDayStateLabel(state: .running)
                .font(.headline)
                .foregroundStyle(Color.accentColor)
                .frame(maxWidth: .infinity, minHeight: 50)
        } else {
            Button {
                start(workout)
            } label: {
                // A list would tint the icon of a label like the button behind it.
                HStack(spacing: 8) {
                    Image(systemName: "play.fill")
                        .accessibilityHidden(true)
                    Text(String(appLocalized: "Start now"))
                }
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent)
        }
    }
}

/// Exercises with their targets; each one opens its page. Used for planned workouts and the days of a plan.
struct PlannedExerciseRows: View {
    @Environment(GymStore.self) private var store
    let exercises: [PlanExercise]
    /// Indents the rows below the row of their day.
    var leadingPadding: CGFloat = 0
    var showsNotes = true

    var body: some View {
        if exercises.isEmpty {
            Text(String(appLocalized: "No exercises yet."))
                .font(.subheadline)
                .foregroundStyle(.secondaryText)
        }
        let labels = exercises.supersetLabels
        ForEach(Array(exercises.enumerated()), id: \.offset) { index, exercise in
            let name =
                store.snapshot.exercises.first { $0.id == exercise.exerciseId }?.name
                ?? String(appLocalized: "Exercise")
            NavigationLink {
                ExerciseDetailView(exerciseId: exercise.exerciseId)
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(labels[index]). \(name)")
                            .font(.subheadline.weight(.medium))
                        Text(
                            AppFormatting.formatPlanExercise(
                                exercise,
                                exercises: store.snapshot.exercises
                            )
                        )
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                        if showsNotes, let note = exercise.note {
                            Text(note)
                                .font(.caption)
                                .foregroundStyle(.secondaryText)
                        }
                    }
                    Spacer()
                    if labels[index].last?.isLetter == true {
                        SupersetIcon()
                    }
                }
                .padding(.leading, leadingPadding)
            }
        }
    }
}
