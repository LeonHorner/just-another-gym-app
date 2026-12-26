import GymCore
import SwiftUI

/// Row of the scrolling calendar. Weeks are rows of their own, so that the calendar can center a day.
enum CalendarRow: Hashable, Sendable {
    /// Name of the month that starts on this date.
    case title(month: Date)
    /// Seven slots; slots that belong to a neighboring month are `nil`.
    case week([Date?])

    func contains(_ day: Date) -> Bool {
        guard case .week(let days) = self else { return false }
        return days.contains(day)
    }
}

/// Pure date-grid and session-lookup helpers for the monthly training calendar.
struct TrainingCalendarModel: Sendable {
    /// Months before the current one that the calendar always offers, even without workouts.
    private static let minimumPastMonths = 11
    /// Months after the current one, so that today is not stuck at the bottom edge.
    private static let futureMonths = 1

    /// Returns the first day of every month the calendar scrolls through, oldest first. Covers
    /// every session and body weight, the current month, the next one and at least the eleven months before.
    static func months(
        now: Date,
        sessions: [WorkoutSession],
        bodyWeights: [BodyWeightEntry] = [],
        calendar: Calendar
    ) -> [Date] {
        guard
            let currentMonth = startOfMonth(for: now, calendar: calendar),
            let minimumStart = calendar.date(
                byAdding: .month,
                value: -minimumPastMonths,
                to: currentMonth
            ),
            let futureMonth = calendar.date(byAdding: .month, value: futureMonths, to: currentMonth)
        else { return [] }

        let usedDates = sessions.map(\.startedAt) + bodyWeights.map(\.measuredAt)
        let firstDate = min(usedDates.min() ?? minimumStart, minimumStart)
        let lastDate = max(usedDates.max() ?? futureMonth, futureMonth)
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

    /// Returns the title and the weeks of all `months` in the order the calendar shows them.
    static func rows(for months: [Date], calendar: Calendar) -> [CalendarRow] {
        months.flatMap { month -> [CalendarRow] in
            let slots = monthDays(for: month, calendar: calendar)
            let weeks = stride(from: 0, to: slots.count, by: 7).map { start -> CalendarRow in
                let days = Array(slots[start..<min(start + 7, slots.count)])
                return .week(days + Array(repeating: nil, count: 7 - days.count))
            }
            return [.title(month: month)] + weeks
        }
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
        return
            allSessions
            .filter { calendar.startOfDay(for: $0.startedAt) == targetDay }
            .sorted { $0.startedAt > $1.startedAt }
    }

    /// Returns the start of every day with a body weight.
    static func weighedDays(from entries: [BodyWeightEntry], calendar: Calendar) -> Set<Date> {
        Set(entries.map { calendar.startOfDay(for: $0.measuredAt) })
    }

    /// Returns the body weights of `day`, oldest first.
    static func bodyWeights(on day: Date, from entries: [BodyWeightEntry], calendar: Calendar)
        -> [BodyWeightEntry]
    {
        entries
            .filter { calendar.isDate($0.measuredAt, inSameDayAs: day) }
            .sorted { $0.measuredAt < $1.measuredAt }
    }
}

/// Vertically scrolling calendar highlighting training days with green dots and days with a body weight
/// with blue ones. Opens with today selected. Tapping a day lists its workouts and weights below, tapping it again hides them. Workouts open inside the same sheet.
struct TrainingCalendarSheet: View {
    /// Workouts of a day that are visible at once; more scroll.
    private static let maxVisibleSessions = 2
    private static let columnSpacing: CGFloat = 4

    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.tracksBodyWeight) private var tracksBodyWeight
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `nil` while no workouts are listed and the calendar uses the whole sheet.
    @State private var selectedDate: Date?
    @State private var openedSession: WorkoutSession?
    @State private var sessionToDelete: WorkoutSession?
    @State private var editedWeight: BodyWeightEntry?
    @State private var weightToDelete: BodyWeightEntry?
    @State private var isAddingWeight = false
    @State private var contentHeight: CGFloat = 0
    /// The calendar appears again after a workout was viewed and must keep its position then.
    @State private var didShowToday = false
    /// Today stays in the middle while its workouts take their space, until a day is tapped.
    @State private var keepsTodayCentered = true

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

    var body: some View {
        let sessions = store.snapshot.sessions
        let bodyWeights = tracksBodyWeight ? store.snapshot.bodyWeights : []
        let months = TrainingCalendarModel.months(
            now: today,
            sessions: sessions,
            bodyWeights: bodyWeights,
            calendar: calendar
        )
        let rows = TrainingCalendarModel.rows(for: months, calendar: calendar)
        let sessionCounts = TrainingCalendarModel.sessionCounts(from: sessions, calendar: calendar)
        let weighedDays = TrainingCalendarModel.weighedDays(from: bodyWeights, calendar: calendar)

        NavigationStack {
            ScrollViewReader { proxy in
                VStack(spacing: 0) {
                    if tracksBodyWeight {
                        legend
                    }
                    weekdayRow
                    Divider()
                    calendarList(rows: rows, sessionCounts: sessionCounts, weighedDays: weighedDays)
                        .onAppear {
                            guard !didShowToday else { return }
                            didShowToday = true
                            selectedDate = today
                            show(today, in: rows, anchor: .center, proxy: proxy)
                        }
                        .onGeometryChange(for: CGFloat.self) {
                            $0.size.height
                        } action: { oldHeight, newHeight in
                            // The workouts of the selected day must not cover the day itself.
                            guard newHeight < oldHeight, openedSession == nil, let selectedDate
                            else { return }
                            show(
                                selectedDate,
                                in: rows,
                                anchor: keepsTodayCentered ? .center : nil,
                                proxy: proxy
                            )
                        }
                    if let selectedDate {
                        Divider()
                        selectedDayPanel(
                            day: selectedDate,
                            sessions: sessions,
                            bodyWeights: bodyWeights
                        )
                    }
                }
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: {
                    contentHeight = $0
                }
                .background(Color(.systemGroupedBackground))
                .navigationTitle(String(appLocalized: "Training calendar"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(String(appLocalized: "Today")) {
                            keepsTodayCentered = true
                            selectedDate = today
                            withAnimation(reduceMotion ? nil : .default) {
                                show(today, in: rows, anchor: .center, proxy: proxy)
                            }
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(String(appLocalized: "Done")) {
                            dismiss()
                        }
                    }
                }
                .navigationDestination(item: $openedSession) { session in
                    SessionEditorView(session: session, isPushed: true)
                }
                .sheet(isPresented: $isAddingWeight) {
                    BodyWeightEditorSheet(entry: nil, store: store, day: selectedDate)
                }
                .sheet(item: $editedWeight) { entry in
                    BodyWeightEditorSheet(entry: entry, store: store)
                }
            }
        }
    }

    /// Scrolls to the week of `day`; without an anchor only as far as needed to make it visible.
    private func show(
        _ day: Date,
        in rows: [CalendarRow],
        anchor: UnitPoint?,
        proxy: ScrollViewProxy
    ) {
        guard let row = rows.first(where: { $0.contains(day) }) else { return }
        proxy.scrollTo(row, anchor: anchor)
    }

    /// Explains the dots, side by side or below each other with large text. VoiceOver reads the meaning with each day.
    private var legend: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 20) { legendEntries }
            VStack(alignment: .leading, spacing: 4) { legendEntries }
        }
        .padding(.horizontal)
        .padding(.top, 8)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var legendEntries: some View {
        legendEntry(String(appLocalized: "Workout"), color: .green)
        legendEntry(String(appLocalized: "Body weight"), color: .accentColor)
    }

    private func legendEntry(_ text: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondaryText)
        }
    }

    private var weekdayRow: some View {
        HStack(spacing: Self.columnSpacing) {
            ForEach(
                Array(TrainingCalendarModel.weekdaySymbols(calendar: calendar).enumerated()),
                id: \.offset
            ) { _, symbol in
                Text(symbol)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .accessibilityHidden(true)
    }

    private func calendarList(
        rows: [CalendarRow],
        sessionCounts: [Date: Int],
        weighedDays: Set<Date>
    ) -> some View {
        ScrollView {
            LazyVStack(spacing: 6) {
                ForEach(rows, id: \.self) { row in
                    switch row {
                    case .title(let month):
                        monthTitle(month: month, sessionCounts: sessionCounts)
                    case .week(let days):
                        weekRow(days: days, sessionCounts: sessionCounts, weighedDays: weighedDays)
                    }
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 12)
        }
    }

    private func monthTitle(month: Date, sessionCounts: [Date: Int]) -> some View {
        let monthCount = TrainingCalendarModel.monthDays(for: month, calendar: calendar)
            .compactMap { $0 }
            .reduce(0) { $0 + sessionCounts[$1, default: 0] }

        return HStack(spacing: 6) {
            Text(month.formatted(.dateTime.month(.wide).year().locale(AppFormatting.dateLocale)))
                .font(.headline)
            Spacer()
            if monthCount > 0 {
                Circle()
                    .fill(Color.green)
                    .frame(width: 7, height: 7)
            }
            // Nothing can be logged in a coming month yet, so an empty count would say nothing.
            if monthCount > 0 || month <= today {
                Text(AppFormatting.formatSessionCount(monthCount))
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
            }
        }
        .padding(.top, 18)
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func weekRow(days: [Date?], sessionCounts: [Date: Int], weighedDays: Set<Date>)
        -> some View
    {
        HStack(spacing: Self.columnSpacing) {
            ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                if let day {
                    dayCell(
                        date: day,
                        sessionCount: sessionCounts[day, default: 0],
                        hasBodyWeight: weighedDays.contains(day)
                    )
                } else {
                    Color.clear
                        .frame(maxWidth: .infinity, minHeight: 44, maxHeight: 44)
                        .accessibilityHidden(true)
                }
            }
        }
    }

    private func dayCell(date: Date, sessionCount: Int, hasBodyWeight: Bool) -> some View {
        let isToday = date == today
        let isSelected = date == selectedDate
        let dayNumber = calendar.component(.day, from: date)

        return Button {
            keepsTodayCentered = false
            selectedDate = isSelected ? nil : date
        } label: {
            VStack(spacing: 3) {
                Text("\(dayNumber)")
                    .font(.subheadline.weight(isSelected || isToday ? .bold : .regular))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(
                        isSelected
                            ? Color.white : date > today ? Color.secondaryText : Color.primary
                    )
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

                HStack(spacing: 3) {
                    // An invisible dot keeps the height of days without anything logged.
                    if sessionCount > 0 || !hasBodyWeight {
                        Circle()
                            .fill(sessionCount > 0 ? Color.green : Color.clear)
                            .frame(width: 7, height: 7)
                    }
                    if hasBodyWeight {
                        Circle()
                            .fill(Color.accentColor)
                            .frame(width: 7, height: 7)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            dayAccessibilityLabel(
                date: date,
                sessionCount: sessionCount,
                hasBodyWeight: hasBodyWeight
            )
        )
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Workouts and body weights of the selected day: as high as needed, but at most half of the sheet.
    private func selectedDayPanel(
        day: Date,
        sessions allSessions: [WorkoutSession],
        bodyWeights: [BodyWeightEntry]
    ) -> some View {
        let sessions = TrainingCalendarModel.sessions(
            on: day,
            from: allSessions,
            calendar: calendar
        )

        return ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                selectedDayTitle(day: day, sessionCount: sessions.count)
                // With accessibility text sizes the whole panel scrolls instead.
                if sessions.count <= Self.maxVisibleSessions || dynamicTypeSize.isAccessibilitySize
                {
                    sessionRows(sessions)
                } else {
                    // The first rows are only measured: they set the height in which all rows scroll.
                    sessionRows(Array(sessions.prefix(Self.maxVisibleSessions)))
                        .hidden()
                        .overlay {
                            ScrollView {
                                sessionRows(sessions)
                            }
                            .scrollIndicatorsFlash(onAppear: true)
                            .id(day)
                        }
                }
                if tracksBodyWeight {
                    ForEach(
                        TrainingCalendarModel.bodyWeights(
                            on: day,
                            from: bodyWeights,
                            calendar: calendar
                        )
                    ) { entry in
                        bodyWeightRow(entry)
                    }
                    if day <= today {
                        Button {
                            isAddingWeight = true
                        } label: {
                            Label(String(appLocalized: "Log weight"), systemImage: "plus")
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .padding(.horizontal, 12)
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: contentHeight / 2)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(.secondarySystemGroupedBackground))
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
        .alert(
            String(appLocalized: "Delete entry"),
            isPresented: Binding(
                get: { weightToDelete != nil },
                set: { if !$0 { weightToDelete = nil } }
            ),
            presenting: weightToDelete
        ) { entry in
            Button(String(appLocalized: "Delete"), role: .destructive) {
                store.deleteBodyWeight(id: entry.id)
            }
            Button(String(appLocalized: "Cancel"), role: .cancel) {}
        } message: { entry in
            let day = AppFormatting.formatDate(entry.measuredAt, date: .abbreviated, time: .omitted)
            Text(String(appLocalized: "The body weight of \(day) is removed."))
        }
    }

    private func bodyWeightRow(_ entry: BodyWeightEntry) -> some View {
        Button {
            editedWeight = entry
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(appLocalized: "Body weight"))
                        .font(.body.weight(.semibold))
                    Text(
                        AppFormatting.formatDate(entry.measuredAt, date: .omitted, time: .shortened)
                    )
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
                }
                Spacer()
                Text(AppFormatting.formatWeight(entry.weight, unit: store.weightUnit))
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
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
                weightToDelete = entry
            } label: {
                Label(String(appLocalized: "Delete entry"), systemImage: "trash")
            }
        }
    }

    /// The count moves below the date when large text leaves no room beside it.
    private func selectedDayTitle(day: Date, sessionCount: Int) -> some View {
        let date = Text(
            day.formatted(
                .dateTime.weekday(.wide).day().month(.wide).locale(AppFormatting.dateLocale)
            )
        )
        .font(.headline)
        let count = Text(
            sessionCount == 0
                ? String(appLocalized: "No workout")
                : AppFormatting.formatSessionCount(sessionCount)
        )
        .font(.subheadline)
        .foregroundStyle(.secondaryText)

        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                date.lineLimit(1)
                Spacer(minLength: 8)
                count.lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 2) {
                date
                count
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func sessionRows(_ sessions: [WorkoutSession]) -> some View {
        if !sessions.isEmpty {
            VStack(spacing: 8) {
                ForEach(sessions) { session in
                    Button {
                        openedSession = session
                    } label: {
                        HStack {
                            VStack(
                                alignment: .leading,
                                spacing: dynamicTypeSize.isAccessibilitySize ? 4 : 2
                            ) {
                                Text(store.workoutTitle(for: session))
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text(sessionMetadata(session))
                                    .font(.caption)
                                    .foregroundStyle(.secondaryText)
                                if dynamicTypeSize.isAccessibilitySize {
                                    Text(AppFormatting.formatSetCount(workingSetCount(in: session)))
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.secondaryText)
                                        .monospacedDigit()
                                }
                            }
                            Spacer()
                            if !dynamicTypeSize.isAccessibilitySize {
                                Text(AppFormatting.formatSetCount(workingSetCount(in: session)))
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondaryText)
                                    .monospacedDigit()
                            }
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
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

    private func dayAccessibilityLabel(date: Date, sessionCount: Int, hasBodyWeight: Bool) -> String
    {
        let label = trainingAccessibilityLabel(date: date, sessionCount: sessionCount)
        return hasBodyWeight ? "\(label), \(String(appLocalized: "Body weight"))" : label
    }

    private func trainingAccessibilityLabel(date: Date, sessionCount: Int) -> String {
        let formatted = AppFormatting.formatDate(date, date: .complete, time: .omitted)
        if sessionCount > 0 {
            return "\(formatted), \(AppFormatting.formatSessionCount(sessionCount))"
        }
        return date > today ? formatted : String(appLocalized: "\(formatted), rest day")
    }
}

#Preview {
    TrainingCalendarSheet()
        .environment(GymStore.makePreviewStore(populated: true))
}
