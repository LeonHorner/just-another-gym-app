import Foundation
import Testing

@testable import GymCore

@Suite("AIExchange")
struct AIExchangeTests {
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeFixtureSnapshot() -> (
        GymDataSnapshot, Plan, Exercise, Exercise, Variant, Variant
    ) {
        let gym = Gym(name: "Main Gym")
        let press = Exercise(name: "Chest Press", primaryMuscles: ["Chest"])
        let row = Exercise(name: "Cable Row", primaryMuscles: ["Back"])
        let pressVariant = Variant(
            exerciseId: press.id,
            gymAvailability: .selectedGyms,
            gymIds: [gym.id],
            equipment: "Machine",
            weightStep: 2.5
        )
        let rowVariant = Variant(
            exerciseId: row.id,
            gymAvailability: .allGyms,
            equipment: "Cable",
            weightStep: 2.5
        )

        let version = PlanVersion(
            createdAt: fixedNow.addingTimeInterval(-30 * 86_400),
            reason: "Initial plan",
            days: [
                TrainingDay(
                    name: "Upper A",
                    exercises: [
                        PlanExercise(
                            exerciseId: press.id,
                            sets: 3,
                            repRange: .hypertrophy,
                            restSeconds: 120
                        ),
                        PlanExercise(
                            exerciseId: row.id,
                            sets: 3,
                            repRange: .hypertrophy,
                            restSeconds: 90
                        ),
                    ]
                )
            ]
        )
        let plan = Plan(name: "Upper / Lower", versions: [version])

        let recentSession = WorkoutSession(
            planVersionId: version.id,
            trainingDayId: version.days[0].id,
            gymId: gym.id,
            startedAt: fixedNow.addingTimeInterval(-7 * 86_400),
            exercises: [
                SessionExercise(
                    variantId: pressVariant.id,
                    sets: [
                        WorkoutSet(type: .warmUp, weight: 30, reps: 8),
                        WorkoutSet(type: .working, weight: 60, reps: 10),
                    ]
                )
            ]
        )
        let oldSession = WorkoutSession(
            planVersionId: version.id,
            trainingDayId: version.days[0].id,
            gymId: gym.id,
            startedAt: fixedNow.addingTimeInterval(-90 * 86_400),
            exercises: [
                SessionExercise(
                    variantId: rowVariant.id,
                    sets: [WorkoutSet(type: .working, weight: 40, reps: 12)]
                )
            ]
        )

        let snapshot = GymDataSnapshot(
            weightUnit: .kg,
            gyms: [gym],
            exercises: [press, row],
            variants: [pressVariant, rowVariant],
            plans: [plan],
            sessions: [oldSession, recentSession]
        )
        return (snapshot, plan, press, row, pressVariant, rowVariant)
    }

    @Test("AI export includes plan, rules, gyms, optional request and filters history to window")
    func exportFiltersWindowAndExcludesWarmUps() {
        let (snapshot, plan, _, _, _, _) = makeFixtureSnapshot()

        let text = AIExporter.buildExportText(
            snapshot: snapshot,
            activePlan: plan,
            now: fixedNow,
            historyWeeks: 8,
            userRequest: "Prioritize upper chest and add a superset."
        )

        #expect(text.contains("Upper / Lower"))
        #expect(text.contains("Main Gym"))
        #expect(text.contains("Chest Press"))
        #expect(text.contains("Double progression"))
        #expect(text.contains("Prioritize upper chest and add a superset."))
        // Recent working set included, warm-up (30) and 90-day-old Cable Row history excluded.
        #expect(text.contains("\"weight\":60"))
        #expect(!text.contains("\"weight\":30"))
        #expect(!text.contains("\"weight\":40"))
    }

    @Test("AI export names the own rest of a plan entry and otherwise the default of its exercise")
    func exportNamesTheRest() {
        let exercise = Exercise(name: "Bench Press", defaultRestSeconds: 150)
        let entries = [nil, 60].map {
            PlanExercise(exerciseId: exercise.id, sets: 3, repRange: .hypertrophy, restSeconds: $0)
        }
        let plan = Plan(
            name: "Push",
            versions: [
                PlanVersion(
                    createdAt: fixedNow,
                    reason: "",
                    days: [TrainingDay(name: "Push", exercises: entries)]
                )
            ]
        )

        let text = AIExporter.buildExportText(
            snapshot: GymDataSnapshot(exercises: [exercise], plans: [plan]),
            activePlan: plan,
            now: fixedNow
        )

        #expect(text.contains("1. Bench Press: 3×8-12, default rest 150s"))
        #expect(text.contains("2. Bench Press: 3×8-12, rest 60s"))
    }

    @Test(
        "validator parses valid proposal (including code fences), diffs all change kinds and applies new PlanVersion"
    )
    func parseDiffAndApply() throws {
        let (snapshot, plan, _, _, _, _) = makeFixtureSnapshot()
        let json = """
            ```json
            {
              "formatVersion": 1,
              "summary": "Add lateral raises and superset with rows",
              "days": [
                {
                  "name": "Upper A",
                  "exercises": [
                    {
                      "exerciseName": "Chest Press",
                      "sets": 4,
                      "repMin": 6,
                      "repMax": 10,
                      "restSeconds": 120,
                      "supersetGroup": null,
                      "note": "Pause 1s",
                      "reason": "Increase chest intensity"
                    },
                    {
                      "exerciseName": "Lateral Raise",
                      "sets": 3,
                      "repMin": 12,
                      "repMax": 15,
                      "restSeconds": 60,
                      "supersetGroup": 1,
                      "note": null,
                      "reason": "More side delt volume"
                    }
                  ]
                }
              ]
            }
            ```
            """

        let proposal = try AIPlanProposalValidator.parseAndValidate(json)
        let diff = AIPlanProposalValidator.diff(
            proposal: proposal,
            against: plan.latestVersion,
            exercises: snapshot.exercises
        )

        #expect(diff.hasChanges)
        #expect(diff.days.count == 1)
        let changes = diff.days[0].changes
        #expect(changes.contains { $0.exerciseName == "Chest Press" && $0.kind == .modified })
        #expect(changes.contains { $0.exerciseName == "Lateral Raise" && $0.kind == .added })
        #expect(changes.contains { $0.exerciseName == "Cable Row" && $0.kind == .removed })

        let applied = AIPlanProposalValidator.apply(
            proposal: proposal,
            to: plan.latestVersion,
            existingExercises: snapshot.exercises,
            createdAt: fixedNow
        )
        #expect(applied.newExercises.map(\.name) == ["Lateral Raise"])
        #expect(applied.planVersion.reason == "Add lateral raises and superset with rows")
        #expect(applied.planVersion.days[0].exercises.count == 2)
        #expect(applied.planVersion.days[0].exercises[1].supersetGroup == 1)
    }

    /// A proposal with the same exercise on every day. The names may repeat.
    private func proposal(days: [String]) -> AIPlanProposal {
        AIPlanProposal(
            summary: "New order",
            days: days.map { name in
                AIPlanProposalDay(
                    name: name,
                    exercises: [
                        AIPlanProposalExercise(
                            exerciseName: "Squat",
                            sets: 3,
                            repMin: 6,
                            repMax: 10,
                            reason: "Strength"
                        )
                    ]
                )
            }
        )
    }

    @Test(
        "an applied proposal keeps the identity of days with the same name, in their order",
        arguments: [
            // As in the diff, case and outer spaces do not matter.
            (["Pull", " push "], [1, 0]),
            (["Push", "Legs"], [0, nil]),
            (["Full Body", "Full Body", "Full Body"], [2, 3, nil]),
        ] as [([String], [Int?])]
    )
    func appliedProposalKeepsDays(proposed: [String], expected: [Int?]) {
        let current = PlanVersion(
            createdAt: fixedNow,
            days: ["Push", "Pull", "Full Body", "Full Body"].map { TrainingDay(name: $0) }
        )

        let applied = AIPlanProposalValidator.apply(
            proposal: proposal(days: proposed),
            to: current,
            existingExercises: [],
            createdAt: fixedNow
        ).planVersion

        let origins = applied.days.map { day in current.days.firstIndex { $0.id == day.id } }
        #expect(origins == expected)
        #expect(Set(applied.days.map(\.id)).count == proposed.count)
    }

    @Test("accepting a proposal keeps the cycle and its trained days")
    func appliedProposalKeepsCycle() throws {
        let days = ["Push", "Pull"].map { TrainingDay(name: $0) }
        var plan = Plan(name: "Split", versions: [PlanVersion(createdAt: fixedNow, days: days)])
        let sessions = [0, 1, 0].enumerated().map { offset, dayIndex in
            WorkoutSession(
                planVersionId: plan.versions[0].id,
                trainingDayId: days[dayIndex].id,
                startedAt: fixedNow.addingTimeInterval(Double(offset + 1) * 86_400)
            )
        }

        plan.versions.append(
            AIPlanProposalValidator.apply(
                proposal: proposal(days: ["Push", "Pull", "Legs"]),
                to: plan.latestVersion,
                existingExercises: [],
                createdAt: fixedNow.addingTimeInterval(4 * 86_400)
            ).planVersion
        )

        let status = try #require(PlanCycle.status(of: plan, sessions: sessions))
        #expect(status.number == 2)
        #expect(status.trainedDayIds == [days[0].id])
        #expect(status.nextDay.name == "Pull")
    }

    @Test("validator rejects malformed, unsupported version, empty reason and invalid rep range")
    func rejectsInvalidProposals() {
        #expect(throws: AIPlanProposalError.self) {
            _ = try AIPlanProposalValidator.parseAndValidate("{not json")
        }

        let unsupportedVersion = """
            {"formatVersion":99,"summary":"Test","days":[{"name":"A","exercises":[]}]}
            """
        #expect(throws: AIPlanProposalError.unsupportedFormatVersion(99)) {
            _ = try AIPlanProposalValidator.parseAndValidate(unsupportedVersion)
        }

        let missingReason = """
            {"formatVersion":1,"summary":"Test","days":[{"name":"A","exercises":[{"exerciseName":"Squat","sets":3,"repMin":6,"repMax":10,"reason":" "}]}]}
            """
        #expect(throws: AIPlanProposalError.missingReason(dayName: "A", exerciseName: "Squat")) {
            _ = try AIPlanProposalValidator.parseAndValidate(missingReason)
        }

        let badRange = """
            {"formatVersion":1,"summary":"Test","days":[{"name":"A","exercises":[{"exerciseName":"Squat","sets":3,"repMin":12,"repMax":8,"reason":"Typo"}]}]}
            """
        #expect(
            throws: AIPlanProposalError.invalidRepRange(
                dayName: "A",
                exerciseName: "Squat",
                repMin: 12,
                repMax: 8
            )
        ) {
            _ = try AIPlanProposalValidator.parseAndValidate(badRange)
        }
    }
}
