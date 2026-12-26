import Foundation
import GymCore
import Testing

@testable import JustAnotherGymApp

@Suite("Body weight form")
@MainActor
struct BodyWeightFormTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let latest = BodyWeightEntry(
        measuredAt: Date(timeIntervalSince1970: 1_799_900_000),
        weight: 78.2
    )

    private func value(_ form: BodyWeightForm) -> Double? {
        AppFormatting.parseDecimalInput(form.weightText)
    }

    @Test("A new entry starts with the latest weight and the current time")
    func newEntry() throws {
        let entry = try #require(
            BodyWeightForm(entry: nil, latest: latest, unit: .kg, now: now).entry
        )

        #expect(entry.weight == 78.2)
        #expect(entry.measuredAt == now)
        #expect(entry.id != latest.id)
    }

    @Test("Without an entry the weight has to be entered")
    func firstEntry() {
        var form = BodyWeightForm(entry: nil, latest: nil, unit: .kg, now: now)
        #expect(form.weightText.isEmpty)
        #expect(form.entry == nil)

        form.weightText = "80,5"
        #expect(form.entry?.weight == 80.5)
    }

    @Test("Implausible weights are not saved", arguments: ["19.9", "500.1", "7.8.2", "nan"])
    func implausible(text: String) {
        var form = BodyWeightForm(entry: nil, latest: nil, unit: .kg, now: now)
        form.weightText = text
        #expect(form.entry == nil)
    }

    @Test("Editing in pounds keeps the exact weight until the number changes")
    func pounds() throws {
        var form = BodyWeightForm(entry: latest, latest: nil, unit: .lb, now: now)
        #expect(form.entry == latest)

        form.move(by: 1)
        #expect(value(form) == 172.6)
        let changed = try #require(form.entry)
        #expect(changed.id == latest.id)
        #expect(abs(changed.weight - 172.6 * WeightUnit.kilogramsPerPound) < 1e-9)
    }

    @Test(
        "Without a weight the first step shows a usual one",
        arguments: [WeightUnit.kg, .lb],
        [1, -1]
    )
    func firstStep(unit: WeightUnit, steps: Int) {
        var form = BodyWeightForm(entry: nil, latest: nil, unit: unit, now: now)
        form.move(by: steps)
        #expect(value(form) == (unit == .kg ? 70 : 150))
    }

    @Test("Steps do not accumulate rounding errors")
    func steps() {
        var form = BodyWeightForm(entry: nil, latest: latest, unit: .kg, now: now)
        for _ in 1...10 { form.move(by: -1) }
        #expect(value(form) == 77.2)
    }

    @Test("A chosen day keeps the time of day but never lies in the future")
    func chosenDay() throws {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: now)
        let earlier = try #require(calendar.date(byAdding: .day, value: -3, to: start))
        let form = BodyWeightForm(
            entry: nil,
            latest: latest,
            unit: .kg,
            day: earlier,
            now: now,
            calendar: calendar
        )
        #expect(form.measuredAt == calendar.date(byAdding: .day, value: -3, to: now))

        let tomorrow = try #require(calendar.date(byAdding: .day, value: 1, to: start))
        #expect(
            BodyWeightForm(entry: nil, latest: latest, unit: .kg, day: start, now: now).measuredAt
                <= now
        )
        #expect(
            BodyWeightForm(entry: nil, latest: latest, unit: .kg, day: tomorrow, now: now)
                .measuredAt == now
        )
    }

    @Test(
        "The age of a weight counts calendar days",
        arguments: [
            ("2026-12-24T08:00:00Z", "Today"),
            ("2026-12-25T01:00:00Z", "Today"),
            ("2026-12-23T23:00:00Z", "Yesterday"),
            ("2026-12-22T23:00:00Z", "2 days ago"),
        ]
    )
    func age(measuredAt: String, expected: String) throws {
        let language = AppLocalization.shared.current
        AppLocalization.shared.update(
            to: ResolvedLanguage(language: .english, preferredLanguages: ["en"])
        )
        defer { AppLocalization.shared.update(to: language) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let age = AppFormatting.formatAge(
            of: try Date(measuredAt, strategy: .iso8601),
            now: try Date("2026-12-24T12:00:00Z", strategy: .iso8601),
            calendar: calendar
        )

        #expect(age == expected)
    }
}
