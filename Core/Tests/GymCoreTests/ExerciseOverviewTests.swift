import Foundation
import Testing

@testable import GymCore

@Suite("Exercise overview")
struct ExerciseOverviewTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    private static let now = Date(timeIntervalSince1970: 1_797_854_400)  // 2026-12-21 12:00 UTC

    private let bench = Variant(exerciseId: UUID(), equipment: "Barbell")
    private let squat = Variant(exerciseId: UUID(), equipment: "Barbell")
    private let row = Variant(exerciseId: UUID(), equipment: "Cable")
    private let curl = Variant(exerciseId: UUID(), equipment: "Dumbbell")

    private func session(
        daysAgo: Double,
        on day: TrainingDay? = nil,
        _ sets: [(Variant, [(Double?, Int?)])]
    ) -> WorkoutSession {
        WorkoutSession(
            trainingDayId: day?.id,
            startedAt: Self.now.addingTimeInterval(-daysAgo * 86_400),
            exercises: sets.map { variant, sets in
                SessionExercise(
                    variantId: variant.id,
                    sets: sets.map { WorkoutSet(type: .working, weight: $0.0, reps: $0.1) }
                )
            }
        )
    }

    private func day(_ name: String, _ variants: Variant...) -> TrainingDay {
        TrainingDay(
            name: name,
            exercises: variants.map {
                PlanExercise(exerciseId: $0.exerciseId, sets: 3, repRange: .hypertrophy)
            }
        )
    }

    private func trends(_ variants: [Variant], _ sessions: [WorkoutSession]) -> [VariantTrend] {
        StatisticsEngine.variantTrends(
            variants: variants,
            sessions: sessions,
            now: Self.now,
            calendar: Self.calendar
        )
    }

    private func overview(
        _ variants: [Variant],
        _ sessions: [WorkoutSession],
        days: [TrainingDay] = [],
        pinned: [Variant] = [],
        stagnating: [StagnatingVariant] = []
    ) -> ExerciseOverview {
        StatisticsEngine.exerciseOverview(
            trends: trends(variants, sessions),
            variants: variants,
            sessions: sessions,
            trainingDays: days,
            pinnedVariantIds: pinned.map(\.id),
            stagnating: stagnating
        )
    }

    // MARK: - Trend

    @Test("the trend compares the estimated 1RM of the first and last session in the period")
    func trendOfWeights() throws {
        let trend = try #require(
            trends(
                [bench],
                [
                    session(daysAgo: 2, [(bench, [(60, 10), (70, 6)])]),
                    session(daysAgo: 40, [(bench, [(60, 5)])]),
                    session(daysAgo: 100, [(bench, [(20, 5)])]),
                ]
            ).first
        )
        #expect(trend.metric == .estimated1RM)
        #expect(trend.values == [70, 84])
        #expect(trend.change == 14)
        #expect(trend.topSetWeight == 70)
        #expect(trend.topSetReps == 6)
        #expect(trend.lastTrainedAt == Self.now.addingTimeInterval(-2 * 86_400))
    }

    @Test("a session exactly at the start of the period counts, an earlier one does not")
    func periodBoundary() {
        func count(_ daysAgo: Double) -> Int? {
            trends([bench], [session(daysAgo: daysAgo, [(bench, [(60, 10)])])]).first?.values.count
        }
        #expect(count(84) == 1)
        #expect(count(84.01) == 0)
    }

    @Test("a single session has no change")
    func singleSession() {
        let trend = trends([bench], [session(daysAgo: 1, [(bench, [(60, 10)])])]).first
        #expect(trend?.change == nil)
    }

    @Test("without weight the most repetitions count")
    func trendOfRepetitions() {
        let pullUp = Variant(exerciseId: UUID(), equipment: "Bodyweight", weightKind: .bodyweight)
        let trend = trends(
            [pullUp],
            [
                session(daysAgo: 9, [(pullUp, [(nil, 6), (nil, 8)])]),
                session(daysAgo: 2, [(pullUp, [(nil, 9), (nil, 11), (nil, 7)])]),
            ]
        ).first
        #expect(trend?.metric == .reps)
        #expect(trend?.values == [8, 11])
        #expect(trend?.topSetReps == 11)
    }

    @Test("less assistance is an increase")
    func trendOfAssistance() {
        let dip = Variant(exerciseId: UUID(), equipment: "Machine", weightKind: .assisted)
        let trend = trends(
            [dip],
            [
                session(daysAgo: 9, [(dip, [(30, 8), (35, 12)])]),
                session(daysAgo: 2, [(dip, [(20, 6), (20, 8), (30, 12)])]),
            ]
        ).first
        #expect(trend?.metric == .assistance)
        #expect(trend?.change == 10)
        #expect(trend?.topSetWeight == 20)
        #expect(trend?.topSetReps == 8)
    }

    @Test("a variant that was not trained in the period keeps its kind of trend")
    func noSessionInPeriod() {
        let trend = trends([bench], [session(daysAgo: 200, [(bench, [(60, 10)])])]).first
        #expect(trend?.metric == .estimated1RM)
        #expect(trend?.topSetWeight == 60)
    }

    @Test("the progress of an assisted variant follows the least assistance")
    func assistedProgress() {
        let point = StatisticsEngine.progress(
            for: bench.id,
            in: [session(daysAgo: 2, [(bench, [(20, 8), (30, 12)])])],
            kind: .assisted
        ).first
        #expect(point?.topSetWeight == 20)
        #expect(point?.estimated1RM == 0)
    }

    @Test("warm-ups, sets without repetitions, future workouts and unknown variants are ignored")
    func ignoredSets() {
        var warmUp = session(daysAgo: 1, [(bench, [(60, 10)])])
        warmUp.exercises[0].sets[0].type = .warmUp
        let sessions = [
            warmUp,
            session(daysAgo: 2, [(bench, [(60, nil)])]),
            session(daysAgo: -1, [(bench, [(60, 10)])]),
            session(daysAgo: 1, [(squat, [(60, 10)])]),
        ]
        #expect(trends([bench], sessions).isEmpty)
    }

    // MARK: - Overview

    @Test("the plan is grouped by day and starts with the day trained last")
    func planDays() {
        let push = day("Push", bench, curl)
        let pull = day("Pull", row)
        let result = overview(
            [bench, row, curl],
            [
                session(daysAgo: 1, on: pull, [(row, [(50, 10)])]),
                session(daysAgo: 3, on: push, [(bench, [(60, 10)])]),
            ],
            days: [push, TrainingDay(name: "Rest"), pull]
        )
        #expect(result.days.map(\.dayName) == ["Push", "Pull"])
        #expect(result.initialDayId == pull.id)
        #expect(result.days[0].exercises.map(\.exerciseId) == [bench.exerciseId, curl.exerciseId])
        #expect(result.days[0].exercises.map(\.trend?.variantId) == [bench.id, nil])
        #expect(result.recent.isEmpty)
    }

    @Test("an untrained plan starts with its first day")
    func untrainedPlan() {
        let push = day("Push", bench)
        let result = overview([bench, row], [], days: [push, day("Pull", row)])
        #expect(result.initialDayId == push.id)
    }

    @Test("a day shows the variant that was trained on it, otherwise the one trained last")
    func variantOfDay() {
        let machine = Variant(exerciseId: bench.exerciseId, equipment: "Machine")
        let push = day("Push", bench)
        let other = day("Other", bench)
        let result = overview(
            [bench, machine],
            [
                session(daysAgo: 5, on: push, [(bench, [(60, 10)])]),
                session(daysAgo: 1, [(machine, [(40, 10)])]),
            ],
            days: [push, other]
        )
        #expect(
            result.days.map { $0.exercises[0].trend?.variantId } == [bench.id, machine.id]
        )
    }

    @Test("an exercise that is planned twice on a day is listed once")
    func repeatedExercise() {
        let result = overview([bench], [], days: [day("Push", bench, bench)])
        #expect(result.days[0].exercises.count == 1)
    }

    @Test("pinned variants keep their order and are not repeated as recently trained")
    func pinnedVariants() {
        let result = overview(
            [bench, squat, row, curl],
            [
                session(daysAgo: 1, [(bench, [(60, 10)]), (row, [(50, 10)])]),
                session(daysAgo: 200, [(squat, [(90, 5)])]),
            ],
            pinned: [squat, curl, bench]
        )
        // The curl was never trained, so there is nothing to show.
        #expect(result.pinned.map(\.variantId) == [squat.id, bench.id])
        #expect(result.recent.map(\.variantId) == [row.id])
    }

    @Test("a pinned variant stays in the list of its day")
    func pinnedAndPlanned() {
        let push = day("Push", bench)
        let result = overview(
            [bench],
            [session(daysAgo: 1, on: push, [(bench, [(60, 10)])])],
            days: [push],
            pinned: [bench]
        )
        #expect(result.pinned.count == 1)
        #expect(result.days[0].exercises[0].trend?.variantId == bench.id)
    }

    @Test("old exercises are only listed as recent when there is nothing else")
    func oldExercises() {
        let old = session(daysAgo: 200, [(squat, [(90, 5)])])
        let new = session(daysAgo: 1, [(bench, [(60, 10)])])
        #expect(overview([bench, squat], [old, new]).recent.map(\.variantId) == [bench.id])
        #expect(overview([bench, squat], [old]).recent.map(\.variantId) == [squat.id])
    }

    @Test("at most six recently trained variants are listed, the latest first")
    func recentLimit() {
        let variants = (0..<7).map { _ in Variant(exerciseId: UUID(), equipment: "Cable") }
        let sessions = variants.enumerated().map { index, variant in
            session(daysAgo: Double(index), [(variant, [(20, 10)])])
        }
        #expect(
            overview(variants, sessions.reversed()).recent.map(\.variantId)
                == variants.prefix(6).map(\.id)
        )
    }

    @Test("a stagnation is shown on the day it belongs to, and everywhere without a current day")
    func stagnationPerDay() {
        let push = day("Push", bench)
        let upper = day("Upper", bench)
        func flags(_ stagnatingDayId: UUID?) -> [Bool] {
            overview(
                [bench],
                [
                    session(daysAgo: 1, on: push, [(bench, [(60, 10)])]),
                    session(daysAgo: 3, on: upper, [(bench, [(60, 10)])]),
                ],
                days: [push, upper],
                stagnating: [
                    StagnatingVariant(
                        variantId: bench.id,
                        trainingDayId: stagnatingDayId,
                        workingWeight: 60,
                        resetWeight: nil,
                        sessionsWithoutProgress: 3
                    )
                ]
            )
            .days.map { $0.exercises[0].isStagnating }
        }
        #expect(flags(upper.id) == [false, true])
        #expect(flags(nil) == [true, true])
        #expect(flags(UUID()) == [true, true])
    }
}
