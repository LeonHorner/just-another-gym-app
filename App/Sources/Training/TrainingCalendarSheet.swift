import GymCore
import SwiftUI

/// Pure date-grid and session-lookup helpers for the monthly training calendar.
struct TrainingCalendarModel: Sendable {
    /// Months before the current one that the calendar always offers, even without workouts.
    private static let minimumPastMonths = 11

    /// Returns the first day of every month the calendar scrolls through, oldest first. Covers
    /// every session, the current month and at least the eleven months before it.
    static func months(now: Date, sessions: [WorkoutSession], calendar: Calendar) -> [Date] {
        guard
            let currentMonth = startOfMonth(for: now, calendar: calendar),
            let minimumStart = calendar.date(byAdding: .month, value: -minimumPastMonths, to: currentMonth)
        else { return [] }

        let startDates = sessions.map(\.startedAt)
        let firstDate = min(startDates.min() ?? minimumStart, minimumStart)
        let lastDate = max(startDates.max() ?? currentMonth, currentMonth)
        guard
            let firstMonth = startOfMonth(for: firstDate, calendar: calendar),
            let monthCount = calendar.dateComponents([.month], from: firstMonth, to: lastDate).month
        else { return [] }

        return (0...monthCount).compactMap {
            calendar.date(byAdding: .month, value: $0, to: firstMonth)
        }
    }

    static func startOfMonth(for date: Date, calendar: Calendar) -> Date? {
        calendar.dateInterval(of: .month, for: date)?.start
    }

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

    /// Returns the number of sessions per normalized start-of-day date.
    static func sessionCounts(from sessions: [WorkoutSession], calendar: Calendar) -> [Date: Int] {
        sessions.reduce(into: [:]) { counts, session in
            counts[calendar.startOfDay(for: session.startedAt), default: 0] += 1
        }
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

/// Vertically scrolling calendar highlighting training days with green dots and listing the
/// workouts of the selected date below.
struct TrainingCalendarSheet: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var onSelectSession: ((WorkoutSession) -> Void)?

    /// `nil` until the user selects a day; the calendar then shows today.
    @State private var selectedDate: Date?
    @State private var sessionToDelete: WorkoutSession?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    /// Weekday names in the app language; the first weekday stays the one of the iPhone's region.
    private var calendar: Calendar {
        var calendar = Calendar.current
        let firstWeekday = calendar.firstWeekday
        calendar.locale = AppFormatting.dateLocale
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    private var today: Date {
        calendar.startOfDay(for: store.now())
    }

    private var activeSelectedDate: Date {
        selectedDate ?? today
    }

    var body: some View {
        let sessions = store.snapshot.sessions
        let months = TrainingCalendarModel.months(now: today, sessions: sessions, calendar: calendar)
        let sessionCounts = TrainingCalendarModel.sessionCounts(from: sessions, calendar: calendar)
        let selectedSessions = TrainingCalendarModel.sessions(
            on: activeSelectedDate,
            from: sessions,
            calendar: calendar
        )

        NavigationStack {
            ScrollViewReader { proxy in
                GeometryReader { geometry in
                    VStack(spacing: 0) {
                        weekdayRow
                        Divider()
                        monthList(months: months, sessionCounts: sessionCounts)
                            .onAppear {
                                // The list starts at the bottom, which is the current month
                                // unless a workout is dated later.
                                if months.last != currentMonth {
                                    proxy.scrollTo(currentMonth, anchor: .bottom)
                                }
                            }
                        Divider()
                        ScrollView {
                            selectedDayCard(sessions: selectedSessions)
                                .padding(.horizontal)
                                .padding(.vertical, 12)
                        }
                        .frame(height: geometry.size.height * 0.35)
                    }
                }
                .background(Color(.systemGroupedBackground))
                .navigationTitle(String(appLocalized: "Training calendar"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(String(appLocalized: "Today")) {
                            selectedDate = today
                            withAnimation(reduceMotion ? nil : .default) {
                                proxy.scrollTo(currentMonth, anchor: .bottom)
                            }
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(String(appLocalized: "Done")) {
                            dismiss()
                        }
                    }
                }
            }
        }
    }

    private var currentMonth: Date {
        TrainingCalendarModel.startOfMonth(for: today, calendar: calendar) ?? today
    }

    private var weekdayRow: some View {
        LazyVGrid(columns: columns) {
            ForEach(
                Array(TrainingCalendarModel.weekdaySymbols(calendar: calendar).enumerated()),
                id: \.offset
            ) { _, symbol in
                Text(symbol)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .accessibilityHidden(true)
    }

    private func monthList(months: [Date], sessionCounts: [Date: Int]) -> some View {
        ScrollView {
            LazyVStack(spacing: 24) {
                ForEach(months, id: \.self) { month in
                    monthSection(month: month, sessionCounts: sessionCounts)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .defaultScrollAnchor(.bottom, for: .initialOffset)
    }

    private func monthSection(month: Date, sessionCounts: [Date: Int]) -> some View {
        let slots = TrainingCalendarModel.monthDays(for: month, calendar: calendar)
        let monthCount = slots.compactMap { $0 }.reduce(0) { $0 + sessionCounts[$1, default: 0] }

        return VStack(spacing: 10) {
            HStack(spacing: 6) {
                Text(month.formatted(.dateTime.month(.wide).year().locale(AppFormatting.dateLocale)))
                    .font(.headline)
                Spacer()
                if monthCount > 0 {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 7, height: 7)
                }
                Text(AppFormatting.formatSessionCount(monthCount))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(Array(slots.enumerated()), id: \.offset) { _, maybeDate in
                    if let date = maybeDate {
                        dayCell(date: date, sessionCount: sessionCounts[date, default: 0])
                    } else {
                        Color.clear
                            .frame(minHeight: 44)
                            .accessibilityHidden(true)
                    }
                }
            }
        }
    }

    private func dayCell(date: Date, sessionCount: Int) -> some View {
        let isToday = date == today
        let isSelected = date == activeSelectedDate
        let dayNumber = calendar.component(.day, from: date)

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
                    .fill(sessionCount > 0 ? Color.green : Color.clear)
                    .frame(width: 7, height: 7)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(dayAccessibilityLabel(date: date, sessionCount: sessionCount))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func selectedDayCard(sessions: [WorkoutSession]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(activeSelectedDate.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(AppFormatting.dateLocale)))
                .font(.headline)

            if sessions.isEmpty {
                Text(String(appLocalized: "No workout logged on this day."))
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
                                    Text(store.workoutTitle(for: session))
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
                                Label(String(appLocalized: "Delete workout"), systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .solidCardStyle()
        .confirmationDialog(
            String(appLocalized: "Delete this workout?"),
            isPresented: Binding(
                get: { sessionToDelete != nil },
                set: { if !$0 { sessionToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(String(appLocalized: "Delete workout"), role: .destructive) {
                if let target = sessionToDelete {
                    store.deleteSession(id: target.id)
                }
                sessionToDelete = nil
            }
            Button(String(appLocalized: "Cancel"), role: .cancel) {
                sessionToDelete = nil
            }
        } message: {
            Text(String(appLocalized: "This workout will be permanently removed."))
        }
    }

    private func workingSetCount(in session: WorkoutSession) -> Int {
        session.exercises.flatMap(\.sets).filter { $0.type == .working }.count
    }

    private func sessionMetadata(_ session: WorkoutSession) -> String {
        var parts = [
            AppFormatting.formatDate(session.startedAt, date: .omitted, time: .shortened),
            AppFormatting.formatDuration(seconds: session.durationSeconds),
        ]
        if let gymId = session.gymId,
            let gym = store.snapshot.gyms.first(where: { $0.id == gymId })
        {
            parts.insert(gym.name, at: 1)
        }
        return parts.joined(separator: " · ")
    }

    private func dayAccessibilityLabel(date: Date, sessionCount: Int) -> String {
        let formatted = AppFormatting.formatDate(date, date: .complete, time: .omitted)
        if sessionCount > 0 {
            return "\(formatted), \(AppFormatting.formatSessionCount(sessionCount))"
        }
        return String(appLocalized: "\(formatted), rest day")
    }
}

#Preview {
    TrainingCalendarSheet()
        .environment(GymStore.makePreviewStore(populated: true))
}
