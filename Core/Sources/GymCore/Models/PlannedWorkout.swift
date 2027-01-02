import Foundation

/// A day of the Gregorian calendar without a time, so that a planned day stays the same in every time zone.
/// Encoded as `yyyy-MM-dd`.
public struct CalendarDay: Sendable, Hashable, Comparable {
    public let year: Int
    public let month: Int
    public let day: Int

    /// The day of `date` in the time zone of `calendar`.
    public init(_ date: Date, calendar: Calendar) {
        let parts = Self.gregorian(in: calendar.timeZone)
            .dateComponents([.year, .month, .day], from: date)
        year = parts.year ?? 1
        month = parts.month ?? 1
        day = parts.day ?? 1
    }

    /// Nil unless `text` is an existing day written as `yyyy-MM-dd`.
    public init?(_ text: String) {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.map(\.count) == [4, 2, 2],
            parts.joined().utf8.allSatisfy({ (48...57).contains($0) }),
            let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
        else { return nil }
        let components = DateComponents(year: year, month: month, day: day)
        guard year >= 1, components.isValidDate(in: Self.gregorian(in: .gmt)) else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    public var text: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    /// The start of the day in the time zone of `calendar`.
    public func start(in calendar: Calendar) -> Date {
        let gregorian = Self.gregorian(in: calendar.timeZone)
        let noon = gregorian.date(
            from: DateComponents(year: year, month: month, day: day, hour: 12)
        )
        return gregorian.startOfDay(for: noon ?? .distantPast)
    }

    public static func < (lhs: CalendarDay, rhs: CalendarDay) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    private static func gregorian(in timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}

extension CalendarDay: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard let day = CalendarDay(text) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid day: \(text)"
            )
        }
        self = day
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(text)
    }
}

/// A single workout prepared in advance. It belongs to no plan and never changes a cycle.
public struct PlannedWorkout: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: UUID
    public var name: String
    /// Nil for a workout that can be done at any time.
    public var day: CalendarDay?
    /// Gym the workout starts in. Nil takes the gym that is selected at the start.
    public var gymId: UUID?
    public var note: String?
    public var exercises: [PlanExercise]
    public var createdAt: Date
    /// Set once the workout was done.
    public var completedAt: Date?
    /// The session it was done with. The session may have been deleted since.
    public var completedSessionId: UUID?

    public init(
        id: UUID = UUID(),
        name: String,
        day: CalendarDay? = nil,
        gymId: UUID? = nil,
        note: String? = nil,
        exercises: [PlanExercise] = [],
        createdAt: Date,
        completedAt: Date? = nil,
        completedSessionId: UUID? = nil
    ) {
        self.id = id
        self.name = name
        self.day = day
        self.gymId = gymId
        self.note = note
        self.exercises = exercises
        self.createdAt = createdAt
        self.completedAt = completedAt
        self.completedSessionId = completedSessionId
    }

    public var isCompleted: Bool { completedAt != nil }

    /// Marks the workout as done with `session`, at the time the session ended.
    public func completed(with session: WorkoutSession) -> PlannedWorkout {
        var result = self
        result.completedAt = session.startedAt.addingTimeInterval(
            Double(session.durationSeconds ?? 0)
        )
        result.completedSessionId = session.id
        return result
    }

    /// The same workout to plan again, without a day and not done yet.
    public func duplicated(id: UUID = UUID(), createdAt: Date) -> PlannedWorkout {
        PlannedWorkout(
            id: id,
            name: name,
            gymId: gymId,
            note: note,
            exercises: exercises,
            createdAt: createdAt
        )
    }
}

extension [PlannedWorkout] {
    /// Open workouts with a day, earliest first.
    public var dated: [PlannedWorkout] {
        filter { !$0.isCompleted && $0.day != nil }.sortedByDay
    }

    /// Open workouts without a day, in the order they were created.
    public var undated: [PlannedWorkout] {
        filter { !$0.isCompleted && $0.day == nil }.sorted { $0.createdAt < $1.createdAt }
    }

    /// Done workouts, latest first.
    public var completed: [PlannedWorkout] {
        filter(\.isCompleted).sorted {
            ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast)
        }
    }

    /// Open workouts as the home screen offers them: from today on by day, then those without a day, then those whose
    /// day has passed, latest first.
    public func upcoming(today: CalendarDay) -> [PlannedWorkout] {
        let dated = dated
        return dated.filter { $0.day.map { $0 >= today } ?? false }
            + undated
            + dated.filter { $0.day.map { $0 < today } ?? false }.reversed()
    }

    private var sortedByDay: [PlannedWorkout] {
        sorted {
            guard let first = $0.day, let second = $1.day, first != second else {
                return $0.createdAt < $1.createdAt
            }
            return first < second
        }
    }
}
