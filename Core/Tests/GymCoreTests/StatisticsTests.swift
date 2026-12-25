import Foundation
import Testing

@testable import GymCore

@Suite("StatisticsEngine")
struct StatisticsTests {
    private static func utcCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private static func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        utcCalendar().date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    @Test("Epley estimated 1RM returns exact weight for 1 rep and formula for higher reps")
    func epleyFormula() {
        #expect(StatisticsEngine.estimated1RM(weight: 100, reps: 1) == 100)
        #expect(StatisticsEngine.estimated1RM(weight: 60, reps: 12) == 84)
        #expect(StatisticsEngine.estimated1RM(weight: 0, reps: 10) == 0)
        #expect(StatisticsEngine.estimated1RM(weight: 60, reps: 0) == 0)
    }

    @Test("muscleVolume weights primary 1.0, secondary 0.5, excludes warm-ups, and respects window")
    func muscleVolumeWeightingAndWindow() {
        let cal = Self.utcCalendar()
        let now = Self.date(2026, 12, 20)
        let exercise = Exercise(
            name: "Chest Press",
            primaryMuscles: ["Chest"],
            secondaryMuscles: ["Triceps"]
        )
        let variant = Variant(exerciseId: exercise.id, equipment: "Machine", weightStep: 2.5)

        let recentSession = WorkoutSession(
            startedAt: Self.date(2026, 12, 18),
            exercises: [
                SessionExercise(
                    variantId: variant.id,
                    sets: [
                        WorkoutSet(type: .warmUp, weight: 30, reps: 10),
                        WorkoutSet(type: .working, weight: 60, reps: 10),
                        WorkoutSet(type: .working, weight: 60, reps: 10),
                    ]
                )
            ]
        )
        let oldSession = WorkoutSession(
            startedAt: Self.date(2026, 11, 1),
            exercises: [
                SessionExercise(
                    variantId: variant.id,
                    sets: [WorkoutSet(type: .working, weight: 60, reps: 10)]
                )
            ]
        )

        let volumes = StatisticsEngine.muscleVolume(
            sessions: [recentSession, oldSession],
            variants: [variant],
            exercises: [exercise],
            period: .week,
            now: now,
            calendar: cal
        )

        let chest = volumes.first { $0.muscle == "Chest" }
        let triceps = volumes.first { $0.muscle == "Triceps" }
        #expect(chest == MuscleVolume(muscle: "Chest", workingSets: 2.0, tonnage: 1200.0))
        #expect(triceps == MuscleVolume(muscle: "Triceps", workingSets: 1.0, tonnage: 600.0))
    }

    @Test("progress and records compute top set, Epley 1RM and personal bests across history")
    func progressAndRecords() {
        let variant = Variant(exerciseId: UUID(), equipment: "Barbell", weightStep: 2.5)
        let s1 = WorkoutSession(
            startedAt: Self.date(2026, 12, 1),
            exercises: [
                SessionExercise(
                    variantId: variant.id,
                    sets: [
                        WorkoutSet(type: .warmUp, weight: 40, reps: 10),
                        WorkoutSet(type: .working, weight: 60, reps: 12),
                        WorkoutSet(type: .working, weight: 60, reps: 10),
                    ]
                )
            ]
        )
        let s2 = WorkoutSession(
            startedAt: Self.date(2026, 12, 8),
            exercises: [
                SessionExercise(
                    variantId: variant.id,
                    sets: [
                        WorkoutSet(type: .working, weight: 70, reps: 6),
                        WorkoutSet(type: .working, weight: 65, reps: 10),
                    ]
                )
            ]
        )

        let points = StatisticsEngine.progress(for: variant.id, in: [s2, s1])
        #expect(points.count == 2)
        #expect(points[0].topSetWeight == 60)
        #expect(points[0].topSetReps == 12)
        #expect(points[0].estimated1RM == 84)
        #expect(points[1].topSetWeight == 65)
        #expect(points[1].topSetReps == 10)
        #expect(points[1].estimated1RM == WeightMath.normalized(65 * (1.0 + 10.0 / 30.0)))

        let recs = StatisticsEngine.records(for: variant.id, in: [s1, s2])
        #expect(recs?.bestWeight == 70)
        #expect(recs?.bestWeightReps == 6)
        #expect(recs?.bestRepsAtWeight == WeightRepsRecord(weight: 60, reps: 12))
        #expect(recs?.bestEstimated1RM == WeightMath.normalized(65 * (1.0 + 10.0 / 30.0)))
    }

    @Test("frequency counts free workouts in weekly average without changing day recency")
    func frequencyAndDayRecency() {
        let cal = Self.utcCalendar()
        let now = Self.date(2026, 12, 20)
        let push = TrainingDay(name: "Push")
        let legs = TrainingDay(name: "Legs")
        let planVersion = PlanVersion(createdAt: Self.date(2026, 10, 1), days: [push, legs])

        let sessions = [
            WorkoutSession(
                planVersionId: planVersion.id,
                trainingDayId: push.id,
                startedAt: Self.date(2026, 12, 16)
            ),
            WorkoutSession(
                planVersionId: nil,
                trainingDayId: nil,
                startedAt: Self.date(2026, 12, 19)
            ),
        ]

        let summary = StatisticsEngine.frequency(
            sessions: sessions,
            activePlanVersion: planVersion,
            now: now,
            calendar: cal,
            period: .week
        )
        #expect(summary.totalSessionsInWindow == 2)
        #expect(summary.sessionsPerWeek == 2.0)
        #expect(summary.daysSinceTrainingDay[0].daysSinceLastSession == 4)
        #expect(summary.daysSinceTrainingDay[1].daysSinceLastSession == nil)
    }

    @Test("stagnatingVariants flags variants with three flat sessions")
    func stagnatingVariantsDetection() {
        let flat = Variant(exerciseId: UUID(), equipment: "Machine", weightStep: 2.5)
        let progressing = Variant(exerciseId: UUID(), equipment: "Cable", weightStep: 2.5)
        let sessions: [WorkoutSession] = (1...3).map { index in
            WorkoutSession(
                startedAt: Self.date(2026, 12, index * 3),
                exercises: [
                    SessionExercise(
                        variantId: flat.id,
                        sets: [
                            WorkoutSet(type: .working, weight: 60, reps: 10),
                            WorkoutSet(type: .working, weight: 60, reps: 9),
                        ]
                    ),
                    SessionExercise(
                        variantId: progressing.id,
                        sets: [
                            WorkoutSet(type: .working, weight: 30, reps: 8 + index)
                        ]
                    ),
                ]
            )
        }

        let flagged = StatisticsEngine.stagnatingVariants(
            variants: [flat, progressing],
            sessions: sessions
        )
        #expect(flagged.count == 1)
        #expect(flagged[0].variantId == flat.id)
        #expect(flagged[0].workingWeight == 60)
        #expect(flagged[0].resetWeight == 55)
    }

    @Test("empty history returns empty statistics safely")
    func emptyHistory() {
        let cal = Self.utcCalendar()
        let now = Self.date(2026, 12, 20)
        let variantID = UUID()
        #expect(
            StatisticsEngine.muscleVolume(
                sessions: [],
                variants: [],
                exercises: [],
                period: .fourWeeks,
                now: now,
                calendar: cal
            ).isEmpty
        )
        #expect(StatisticsEngine.progress(for: variantID, in: []).isEmpty)
        #expect(StatisticsEngine.records(for: variantID, in: []) == nil)
    }
}
