import Foundation
import GymCore
import Testing

@testable import JustAnotherGymApp

@MainActor
@Suite("Plans versioning and Statistics wiring")
struct PlansAndStatisticsTests {
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

    @Test("The version history describes changes with their old and new value")
    func describesPlanChanges() {
        let press = Exercise(name: "Bench Press")
        let row = Exercise(name: "Row")
        func planExercise(_ exercise: Exercise, sets: Int, rest: Int?) -> PlanExercise {
            PlanExercise(
                exerciseId: exercise.id,
                sets: sets,
                repRange: .hypertrophy,
                restSeconds: rest
            )
        }
        let id = UUID()
        let old = PlanVersion(
            createdAt: fixedNow,
            days: [
                TrainingDay(
                    id: id,
                    name: "Push",
                    exercises: [
                        planExercise(press, sets: 3, rest: nil),
                        planExercise(row, sets: 3, rest: 90),
                    ]
                )
            ]
        )
        let new = PlanVersion(
            createdAt: fixedNow,
            days: [
                TrainingDay(
                    id: id,
                    name: "Chest",
                    exercises: [planExercise(press, sets: 4, rest: 120)]
                )
            ]
        )

        let rows = new.changes(since: old).flatMap {
            PlanChangeRow.rows(for: $0, exercises: [press, row])
        }

        let inherited = String(appLocalized: "Default")
        #expect(
            rows == [
                PlanChangeRow(kind: .renamed, title: "Push → Chest"),
                PlanChangeRow(
                    kind: .changed,
                    title: "Bench Press",
                    details: [
                        String(appLocalized: "Sets: \(3) → \(4)"),
                        String(appLocalized: "Rest: \(inherited) → \("120 s")"),
                    ]
                ),
                PlanChangeRow(kind: .removed, title: "Row", details: ["3×8–12 · 90 s"]),
            ]
        )
    }

    @Test("appending a new PlanVersion preserves prior versions immutably")
    func planVersioningPreservesHistory() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let store = GymStore(modelContainer: container, now: { fixedNow })
        let ex = store.saveExercise(Exercise(name: "Bench Press", primaryMuscles: ["Chest"]))

        let v1 = PlanVersion(
            createdAt: fixedNow.addingTimeInterval(-14 * 86_400),
            reason: "Initial",
            days: [
                TrainingDay(
                    name: "Push",
                    exercises: [PlanExercise(exerciseId: ex.id, sets: 3, repRange: .hypertrophy)]
                )
            ]
        )
        let plan = store.createPlan(name: "Push / Pull", initialVersion: v1)

        let v2 = PlanVersion(
            createdAt: fixedNow,
            reason: "Added volume",
            days: [
                TrainingDay(
                    name: "Push",
                    exercises: [PlanExercise(exerciseId: ex.id, sets: 4, repRange: .strength)]
                )
            ]
        )
        store.appendPlanVersion(v2, toPlan: plan.id)

        let reloaded = try #require(store.snapshot.plans.first { $0.id == plan.id })
        #expect(reloaded.versions.count == 2)
        #expect(reloaded.versions[0].days[0].exercises[0].sets == 3)
        #expect(reloaded.latestVersion?.days[0].exercises[0].sets == 4)
        #expect(reloaded.latestVersion?.reason == "Added volume")
    }

    @Test("AI proposal apply integrates with GymStore without mutating prior version")
    func aiProposalCreatesNewVersion() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let store = GymStore(modelContainer: container, now: { fixedNow })
        let ex = store.saveExercise(Exercise(name: "Row", primaryMuscles: ["Back"]))
        let v1 = PlanVersion(
            createdAt: fixedNow.addingTimeInterval(-7 * 86_400),
            reason: "v1",
            days: [
                TrainingDay(
                    name: "Pull",
                    exercises: [PlanExercise(exerciseId: ex.id, sets: 3, repRange: .hypertrophy)]
                )
            ]
        )
        let plan = store.createPlan(name: "Upper", initialVersion: v1)

        let json = """
            {"formatVersion":1,"summary":"Add curls","days":[{"name":"Pull","exercises":[{"exerciseName":"Row","sets":3,"repMin":8,"repMax":12,"reason":"Keep"},{"exerciseName":"Curl","sets":3,"repMin":10,"repMax":15,"reason":"More arm work"}]}]}
            """
        let proposal = try AIPlanProposalValidator.parseAndValidate(json)
        let applied = AIPlanProposalValidator.apply(
            proposal: proposal,
            to: v1,
            existingExercises: store.snapshot.exercises,
            createdAt: fixedNow
        )
        for added in applied.newExercises { store.saveExercise(added) }
        store.appendPlanVersion(applied.planVersion, toPlan: plan.id)

        let reloaded = try #require(store.snapshot.plans.first { $0.id == plan.id })
        #expect(reloaded.versions.count == 2)
        #expect(reloaded.latestVersion?.days[0].exercises.count == 2)
        #expect(store.snapshot.exercises.contains { $0.name == "Curl" })
    }

    @Test("custom RepRange persists cleanly in SwiftData via GymStore")
    func customRepRangeRoundTrips() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let store = GymStore(modelContainer: container, now: { fixedNow })
        let ex = store.saveExercise(Exercise(name: "Squat", primaryMuscles: ["Quads"]))
        let custom = RepRange(min: 5, max: 8)
        let v1 = PlanVersion(
            createdAt: fixedNow,
            reason: "Strength focus",
            days: [
                TrainingDay(
                    name: "Legs",
                    exercises: [PlanExercise(exerciseId: ex.id, sets: 4, repRange: custom)]
                )
            ]
        )
        let plan = store.createPlan(name: "Strength", initialVersion: v1)

        let reloaded = try #require(store.snapshot.plans.first { $0.id == plan.id })
        #expect(reloaded.latestVersion?.days[0].exercises[0].repRange == custom)
    }

    @Test("The notice before restarting a day names the day and explains the cycle")
    func restartNotice() {
        #expect(AppFormatting.restartTitle(.alreadyTrained, dayName: "Push").contains("Push"))
        #expect(AppFormatting.restartTitle(.makesUpSkip, dayName: "Pull").contains("Pull"))
        #expect(AppFormatting.restartMessage(.alreadyTrained, cycleNumber: 7).contains("7"))
        #expect(
            AppFormatting.restartMessage(.makesUpSkip, cycleNumber: 7)
                != AppFormatting.restartMessage(.alreadyTrained, cycleNumber: 7)
        )
    }

    @Test("Weekly sets have one decimal, and the singular follows the shown number")
    func weeklySetCount() {
        let one = String(appLocalized: "1 set")
        #expect(AppFormatting.formatSetCount(1.0) == one)
        #expect(AppFormatting.formatSetCount(1.04) == one)
        #expect(AppFormatting.formatSetCount(1.12).hasPrefix(AppFormatting.formatNumber(1.1)))
        #expect(AppFormatting.formatSetCount(2.25).hasPrefix(AppFormatting.formatNumber(2.3)))
        #expect(!AppFormatting.formatSetCount(1.12).contains(AppFormatting.formatNumber(1.12)))
    }
}
