import Foundation
import GymCore

/// Input for logging or changing a body weight. The text is a number in `unit`.
struct BodyWeightForm: Equatable {
    var weightText: String
    var measuredAt: Date
    let unit: WeightUnit
    private let id: UUID
    /// Keeps the exact value when the shown number is not changed.
    private let startWeight: Double?

    /// Starts with `entry`, or for a new one with the weight of `latest` on `day`, today by default.
    init(
        entry: BodyWeightEntry?,
        latest: BodyWeightEntry?,
        unit: WeightUnit,
        day: Date? = nil,
        now: Date,
        calendar: Calendar = .current
    ) {
        let weight = (entry ?? latest)?.weight
        weightText = weight.map { AppFormatting.formatWeightNumber($0, unit: unit) } ?? ""
        measuredAt =
            entry?.measuredAt ?? day.map { Self.moment(on: $0, now: now, calendar: calendar) }
            ?? now
        self.unit = unit
        // Only the app that wrote a record of Apple Health can change it, so a changed one is a new entry.
        id = entry.flatMap { $0.source == nil ? $0.id : nil } ?? UUID()
        startWeight = weight
    }

    /// The time of day of `now` on `day`, but never in the future.
    private static func moment(on day: Date, now: Date, calendar: Calendar) -> Date {
        let time = calendar.dateComponents([.hour, .minute, .second], from: now)
        let start = calendar.startOfDay(for: day)
        let moment = calendar.date(
            bySettingHour: time.hour ?? 0,
            minute: time.minute ?? 0,
            second: time.second ?? 0,
            of: start
        )
        return min(moment ?? start, now)
    }

    /// The entry to save, or nil while the weight is missing or implausible.
    var entry: BodyWeightEntry? {
        guard let value = AppFormatting.parseDecimalInput(weightText) else { return nil }
        let kilograms = unit.kilograms(fromValue: value, replacing: startWeight)
        guard BodyWeightEntry.isValid(weight: kilograms) else { return nil }
        return BodyWeightEntry(id: id, measuredAt: measuredAt, weight: kilograms)
    }

    /// Changes the weight by steps of 0.1 kg or 0.2 lb. Without a weight the first step shows a usual one to go on from.
    mutating func move(by steps: Int) {
        guard let current = AppFormatting.parseDecimalInput(weightText) else {
            weightText = AppFormatting.formatNumber(unit == .kg ? 70 : 150)
            return
        }
        let next = max(0, current + Double(steps) * (unit == .kg ? 0.1 : 0.2))
        weightText = AppFormatting.formatNumber((next * 10).rounded() / 10)
    }
}
