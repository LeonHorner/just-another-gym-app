import GymCore
import SwiftUI

/// All planned single workouts: with a date, without one, and done ones to plan them again.
struct PlannedWorkoutsList: View {
    @Environment(GymStore.self) private var store
    @Binding var editedWorkout: PlannedWorkout?
    @State private var openedWorkoutId: UUID?

    private var workouts: [PlannedWorkout] { store.snapshot.plannedWorkouts }

    var body: some View {
        Group {
            if workouts.isEmpty {
                ContentUnavailableView {
                    Label(String(appLocalized: "Nothing planned yet"), systemImage: "calendar")
                } description: {
                    Text(
                        String(
                            appLocalized:
                                "Plan a single workout, with or without a date. It does not change your training plan."
                        )
                    )
                } actions: {
                    Button(String(appLocalized: "Plan workout")) {
                        editedWorkout = PlannedWorkout(name: "", createdAt: store.now())
                    }
                    .buttonStyle(.borderedProminent)
                }
                .background(Color(.systemGroupedBackground))
            } else {
                List {
                    openSection(String(appLocalized: "With a date"), workouts: workouts.dated)
                    openSection(String(appLocalized: "Without a date"), workouts: workouts.undated)
                    completedSection
                }
            }
        }
        .navigationDestination(item: $openedWorkoutId) {
            PlannedWorkoutDetailView(workoutId: $0)
        }
    }

    @ViewBuilder
    private func openSection(_ title: String, workouts: [PlannedWorkout]) -> some View {
        if !workouts.isEmpty {
            Section(title) {
                ForEach(workouts) { workout in
                    PlannedWorkoutRow(workout: workout) { openedWorkoutId = workout.id }
                }
            }
        }
    }

    @ViewBuilder
    private var completedSection: some View {
        let completed = workouts.completed
        if !completed.isEmpty {
            Section(String(appLocalized: "Completed")) {
                ForEach(completed) { workout in
                    VStack(alignment: .leading, spacing: 0) {
                        Button {
                            openedWorkoutId = workout.id
                        } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(workout.name)
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(Color.primary)
                                    PlannedWorkoutCompletedLabel(workout: workout)
                                        .font(.caption)
                                }
                                .multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        // Without this the whole row of the list would act as the button.
                        .buttonStyle(.borderless)
                        Button(String(appLocalized: "Plan again")) {
                            editedWorkout = workout.duplicated(createdAt: store.now())
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: 44)
                        .buttonStyle(.borderless)
                        .accessibilityLabel(
                            "\(String(appLocalized: "Plan again")), \(workout.name)"
                        )
                    }
                }
            }
        }
    }
}

/// Green check and the day the workout was done.
struct PlannedWorkoutCompletedLabel: View {
    let workout: PlannedWorkout

    var body: some View {
        if let completedAt = workout.completedAt {
            let date = AppFormatting.formatDate(completedAt, date: .abbreviated, time: .omitted)
            HStack(spacing: 5) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .accessibilityHidden(true)
                Text(String(appLocalized: "Completed on \(date)"))
                    .foregroundStyle(.secondaryText)
            }
        }
    }
}
