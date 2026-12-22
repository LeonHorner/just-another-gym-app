import GymCore
import SwiftUI

/// Pure date-grid and session-lookup helpers for the monthly training calendar.
struct TrainingCalendarModel: Sendable {
    /// Returns leading `nil` padding slots aligned to `calendar.firstWeekday`, followed by
    /// the start-of-day `Date` for every day in the month containing `monthDate`.
    static func monthDays(for monthDate: Date, calendar: Calendar) -> [Date?] {
        guard
            let monthInterval = calendar.dateInterval(of: .month, for: monthDate),
            let dayRange = calendar.range(of: .day, in: .month, for: monthDate)
        else { return [] }

        let firstDay = calendar.startOfDay(for: monthInterval.start)
        let firstWeekday = calendar.component(.weekday, from: firstDay)
        let leadingPadding = (firstWeekday - calendar.firstWeekday + 7) % 7

        var slots: [Date?] = Array(repeating: nil, count: leadingPadding)
        for dayOffset in 0..<dayRange.count {
            if let day = calendar.date(byAdding: .day, value: dayOffset, to: firstDay) {
                slots.append(calendar.startOfDay(for: day))
            }
        }
        return slots
    }

    /// Returns 7 short weekday symbols rotated to begin with `calendar.firstWeekday`.
    static func weekdaySymbols(calendar: Calendar) -> [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        guard symbols.count == 7 else { return symbols }
        let startIndex = max(0, min(6, calendar.firstWeekday - 1))
        return Array(symbols[startIndex...]) + Array(symbols[..<startIndex])
    }

    /// Returns normalized start-of-day dates in the month of `monthDate` that have at least one session.
    static func trainedDays(
        inMonthOf monthDate: Date,
        from allSessions: [WorkoutSession],
        calendar: Calendar
    ) -> Set<Date> {
        let targetComponents = calendar.dateComponents([.year, .month], from: monthDate)
        var result = Set<Date>()
        for session in allSessions {
            let comps = calendar.dateComponents([.year, .month], from: session.startedAt)
            if comps.year == targetComponents.year && comps.month == targetComponents.month {
                result.insert(calendar.startOfDay(for: session.startedAt))
            }
        }
        return result
    }

    /// Returns all sessions started on `day`, sorted newest first.
    static func sessions(
        on day: Date,
        from allSessions: [WorkoutSession],
        calendar: Calendar
    ) -> [WorkoutSession] {
        let targetDay = calendar.startOfDay(for: day)
        return allSessions
            .filter { calendar.startOfDay(for: $0.startedAt) == targetDay }
            .sorted { $0.startedAt > $1.startedAt }
    }
}

/// Interactive monthly calendar highlighting training days with green dots and listing
/// workouts for the selected date.
struct TrainingCalendarSheet: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var onSelectSession: ((WorkoutSession) -> Void)?

    @State private var displayedMonth: Date = .distantPast
    @State private var selectedDate: Date = .distantPast
    @State private var didInitialize = false
    @State private var sessionToDelete: WorkoutSession?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    private var calendar: Calendar { Calendar.current }

    private var today: Date {
        calendar.startOfDay(for: store.now())
    }

    private var activeMonth: Date {
        didInitialize ? displayedMonth : today
    }

    private var activeSelectedDate: Date {
        didInitialize ? selectedDate : today
    }

    private var isViewingCurrentMonth: Bool {
        let currentComps = calendar.dateComponents([.year, .month], from: today)
        let viewedComps = calendar.dateComponents([.year, .month], from: activeMonth)
        return currentComps.year == viewedComps.year && currentComps.month == viewedComps.month
    }

    private var sessionsInDisplayedMonth: [WorkoutSession] {
        let target = calendar.dateComponents([.year, .month], from: activeMonth)
        return store.snapshot.sessions.filter { session in
            let comps = calendar.dateComponents([.year, .month], from: session.startedAt)
            return comps.year == target.year && comps.month == target.month
        }
    }

    var body: some View {
        let trainedDays = TrainingCalendarModel.trainedDays(
            inMonthOf: activeMonth,
            from: store.snapshot.sessions,
            calendar: calendar
        )
        let monthSlots = TrainingCalendarModel.monthDays(for: activeMonth, calendar: calendar)
        let weekdays = TrainingCalendarModel.weekdaySymbols(calendar: calendar)
        let selectedSessions = TrainingCalendarModel.sessions(
            on: activeSelectedDate,
            from: store.snapshot.sessions,
            calendar: calendar
        )

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    calendarCard(
                        monthSlots: monthSlots,
                        weekdays: weekdays,
                        trainedDays: trainedDays
                    )

                    selectedDayCard(sessions: selectedSessions)
                }
                .padding(.horizontal)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(String(localized: "Training calendar"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !isViewingCurrentMonth {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(String(localized: "Today")) {
                            displayedMonth = today
                            selectedDate = today
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Done")) {
                        dismiss()
                    }
                }
            }
            .onAppear {
                guard !didInitialize else { return }
                let nowDay = calendar.startOfDay(for: store.now())
                displayedMonth = nowDay
                selectedDate = nowDay
                didInitialize = true
            }
        }
    }

    private func calendarCard(
        monthSlots: [Date?],
        weekdays: [String],
        trainedDays: Set<Date>
    ) -> some View {
        VStack(spacing: 14) {
            HStack {
                Button {
                    shiftMonth(by: -1)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(String(localized: "Previous month"))

                Spacer()

                VStack(spacing: 2) {
                    Text(activeMonth.formatted(.dateTime.month(.wide).year()))
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                    Text(AppFormatting.formatSessionCount(sessionsInDisplayedMonth.count))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    shiftMonth(by: 1)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(String(localized: "Next month"))
            }

            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(Array(weekdays.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity)
                }

                ForEach(Array(monthSlots.enumerated()), id: \.offset) { _, maybeDate in
                    if let date = maybeDate {
                        dayCell(date: date, trained: trainedDays.contains(date))
                    } else {
                        Color.clear
                            .frame(minHeight: 44)
                            .accessibilityHidden(true)
                    }
                }
            }

            HStack(spacing: 6) {
                Circle()
                    .fill(Color.green)
                    .frame(width: 7, height: 7)
                Text(String(localized: "Training day"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.top, 2)
        }
        .solidCardStyle()
    }

    private func dayCell(date: Date, trained: Bool) -> some View {
        let isToday = date == today
        let isSelected = date == activeSelectedDate
        let dayNumber = calendar.component(.day, from: date)
        let sessionCount = trained
            ? TrainingCalendarModel.sessions(on: date, from: store.snapshot.sessions, calendar: calendar).count
            : 0

        return Button {
            selectedDate = date
        } label: {
            VStack(spacing: 3) {
                Text("\(dayNumber)")
                    .font(.subheadline.weight(isSelected || isToday ? .bold : .regular))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(isSelected ? .white : .primary)
                    .padding(.horizontal, dynamicTypeSize.isAccessibilitySize ? 4 : 0)
                    .frame(minWidth: 30, minHeight: 30)
                    .background {
                        if isSelected {
                            Capsule().fill(Color.accentColor)
                        }
                    }
                    .overlay {
                        if isToday && !isSelected {
                            Capsule().strokeBorder(Color.accentColor, lineWidth: 1.5)
                        }
                    }

                Circle()
                    .fill(trained ? Color.green : Color.clear)
                    .frame(width: 7, height: 7)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(dayAccessibilityLabel(date: date, sessionCount: sessionCount))
    }

    private func selectedDayCard(sessions: [WorkoutSession]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(activeSelectedDate.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                .font(.headline)

            if sessions.isEmpty {
                Text(String(localized: "No workout logged on this day."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
            } else {
                VStack(spacing: 8) {
                    ForEach(sessions) { session in
                        Button {
                            dismiss()
                            onSelectSession?(session)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: dynamicTypeSize.isAccessibilitySize ? 4 : 2) {
                                    Text(sessionTitle(session))
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(sessionMetadata(session))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    if dynamicTypeSize.isAccessibilitySize {
                                        Text(AppFormatting.formatSetCount(workingSetCount(in: session)))
                                            .font(.caption.weight(.medium))
                                            .foregroundStyle(.secondary)
                                            .monospacedDigit()
                                    }
                                }
                                Spacer()
                                if !dynamicTypeSize.isAccessibilitySize {
                                    Text(AppFormatting.formatSetCount(workingSetCount(in: session)))
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                }
                                if onSelectSession != nil {
                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            .frame(minHeight: 44)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color(.tertiarySystemGroupedBackground))
                            )
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                sessionToDelete = session
                            } label: {
                                Label(String(localized: "Delete workout"), systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .solidCardStyle()
        .confirmationDialog(
            String(localized: "Delete this workout?"),
            isPresented: Binding(
                get: { sessionToDelete != nil },
                set: { if !$0 { sessionToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(String(localized: "Delete workout"), role: .destructive) {
                if let target = sessionToDelete {
                    store.deleteSession(id: target.id)
                }
                sessionToDelete = nil
            }
            Button(String(localized: "Cancel"), role: .cancel) {
                sessionToDelete = nil
            }
        } message: {
            Text(String(localized: "This workout will be permanently removed."))
        }
    }

    private func shiftMonth(by value: Int) {
        if let updated = calendar.date(byAdding: .month, value: value, to: activeMonth) {
            displayedMonth = updated
        }
    }

    private func workingSetCount(in session: WorkoutSession) -> Int {
        session.exercises.flatMap(\.sets).filter { $0.type == .working }.count
    }

    private func sessionMetadata(_ session: WorkoutSession) -> String {
        var parts = [
            session.startedAt.formatted(date: .omitted, time: .shortened),
            AppFormatting.formatDuration(seconds: session.durationSeconds),
        ]
        if let gymId = session.gymId,
            let gym = store.snapshot.gyms.first(where: { $0.id == gymId })
        {
            parts.insert(gym.name, at: 1)
        }
        return parts.joined(separator: " · ")
    }

    private func sessionTitle(_ session: WorkoutSession) -> String {
        if session.isFreeWorkout {
            return String(localized: "Free workout")
        }
        if let dayId = session.trainingDayId {
            for plan in store.snapshot.plans {
                for version in plan.versions {
                    if let day = version.days.first(where: { $0.id == dayId }) {
                        return day.name
                    }
                }
            }
        }
        return String(localized: "Workout")
    }

    private func dayAccessibilityLabel(date: Date, sessionCount: Int) -> String {
        let formatted = date.formatted(date: .complete, time: .omitted)
        if sessionCount > 0 {
            return "\(formatted), \(AppFormatting.formatSessionCount(sessionCount))"
        }
        return String(localized: "\(formatted), rest day")
    }
}

#Preview {
    TrainingCalendarSheet()
        .environment(GymStore.makePreviewStore(populated: true))
}
