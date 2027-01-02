import GymCore
import SwiftUI

/// Name and summary of a planned single workout, which opens its page, with a button that starts it right away.
struct PlannedWorkoutRow: View {
    @Environment(GymStore.self) private var store
    @Environment(\.startPlannedWorkout) private var start
    @Environment(\.runningPlannedWorkoutId) private var runningId
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let workout: PlannedWorkout
    /// Not needed below the date itself.
    var showsDay = true
    let onOpen: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onOpen) {
                HStack(spacing: 12) {
                    // The largest text sizes need the width for the name.
                    if showsDay, workout.day != nil, !dynamicTypeSize.isAccessibilitySize {
                        Image(systemName: "calendar")
                            .foregroundStyle(.tint)
                            .accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(workout.name)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Color.primary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(
                            AppFormatting.formatPlannedWorkout(
                                workout,
                                showsDay: showsDay,
                                now: store.now()
                            )
                        )
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            // Without this the whole row of a list would act as the button.
            .buttonStyle(.borderless)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)

            if runningId == workout.id {
                PlanDayStateLabel(state: .running)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
            } else {
                Button {
                    start(workout)
                } label: {
                    Image(systemName: "play.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.tint)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(String(appLocalized: "Start \(workout.name)"))
            }
        }
    }
}

/// Starts a planned single workout in its gym, or asks first when another workout is running.
typealias StartPlannedWorkout = @MainActor (PlannedWorkout) -> Void

extension EnvironmentValues {
    @Entry var startPlannedWorkout: StartPlannedWorkout = { _ in }
}

extension AppFormatting {
    /// "Today", or the weekday and the date, with the year only when it is another one.
    static func formatPlannedDay(_ day: CalendarDay, now: Date, calendar: Calendar = .current)
        -> String
    {
        let today = CalendarDay(now, calendar: calendar)
        if day == today { return String(appLocalized: "Today") }
        let style = Date.FormatStyle(locale: dateLocale, timeZone: calendar.timeZone)
            .weekday(.abbreviated).day().month(.abbreviated)
        return day.start(in: calendar).formatted(day.year == today.year ? style : style.year())
    }

    static func formatPlannedWorkout(_ workout: PlannedWorkout, showsDay: Bool = true, now: Date)
        -> String
    {
        let exercises = formatExerciseCount(workout.exercises.count)
        guard showsDay else { return exercises }
        let day =
            workout.day.map { formatPlannedDay($0, now: now) }
            ?? String(appLocalized: "Without a date")
        return "\(day) · \(exercises)"
    }

    static func formatPlannedCount(_ count: Int) -> String {
        String(appLocalized: "\(count) planned")
    }
}
