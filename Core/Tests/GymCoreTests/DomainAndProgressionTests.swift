import Foundation
import Testing

@testable import GymCore

@Suite("Domain models and progression edge cases")
struct DomainAndProgressionTests {
    @Test("roundToNearest rounds exact ties down for weightStep")
    func roundToNearestTiesDownStep() {
        // 53.75 lies exactly halfway between 52.5 and 55.0 on a 2.5 kg step.
        let rounded = WeightMath.roundToNearest(target: 53.75, step: 2.5, availableWeights: nil)
        #expect(rounded == 52.5)
    }

    @Test("roundToNearest rounds exact ties down for availableWeights")
    func roundToNearestTiesDownStack() {
        // 50 lies exactly halfway between 40 and 60.
        let rounded = WeightMath.roundToNearest(
            target: 50,
            step: nil,
            availableWeights: [60, 40, 80]
        )
        #expect(rounded == 40)
    }

    @Test("assisted weight cannot go below zero when increasing load")
    func assistedClampsAtZero() {
        let next = WeightMath.nextLoadWeight(
            from: 2.5,
            kind: .assisted,
            step: 5,
            availableWeights: nil
        )
        #expect(next == 0)
    }

    @Test("bodyweight variant returns nil load suggestions")
    func bodyweightProgression() {
        let variant = Variant(exerciseId: UUID(), equipment: "Pull-up bar", weightKind: .bodyweight)
        let suggestion = ProgressionEngine.suggestNextSession(
            variant: variant,
            repRange: .hypertrophy,
            plannedSets: 3,
            history: [
                [
                    WorkoutSet(type: .working, reps: 10),
                    WorkoutSet(type: .working, reps: 9),
                    WorkoutSet(type: .working, reps: 8),
                ]
            ]
        )
        #expect(suggestion.action == .hold)
        #expect(suggestion.workingWeight == nil)
        #expect(suggestion.targetReps == [11, 10, 9])
    }

    @Test("warm-up suggestion derives 60% x 8 then 75% x 5 rounded to step")
    func warmUpSuggestionDerivation() {
        let variant = Variant(
            exerciseId: UUID(),
            equipment: "Machine",
            weightKind: .absolute,
            weightStep: 2.5
        )
        let first = ProgressionEngine.suggestWarmUpSet(
            workingWeight: 60,
            variant: variant,
            existingWarmUpCount: 0
        )
        let second = ProgressionEngine.suggestWarmUpSet(
            workingWeight: 60,
            variant: variant,
            existingWarmUpCount: 1
        )
        #expect(first == WarmUpSuggestion(weight: 35, reps: 8))
        #expect(second == WarmUpSuggestion(weight: 45, reps: 5))
    }

    @Test(
        "Rest after a warm-up is at most one minute and never longer than the exercise's rest",
        arguments: [(180, 60), (60, 60), (45, 45), (0, 0)]
    )
    func restAfterWarmUp(exerciseRest: Int, expected: Int) {
        #expect(
            ProgressionEngine.restSecondsAfterWarmUp(exerciseRestSeconds: exerciseRest) == expected
        )
    }

    @Test("VariantResolver handles allGyms, selectedGyms, empty unassigned, and nil gym")
    func variantResolverAvailability() {
        let exerciseID = UUID()
        let gymA = UUID()
        let gymB = UUID()

        let universal = Variant(
            exerciseId: exerciseID,
            gymAvailability: .allGyms,
            equipment: "Dumbbell"
        )
        let machineA = Variant(
            exerciseId: exerciseID,
            gymAvailability: .selectedGyms,
            gymIds: [gymA],
            equipment: "Machine A"
        )
        let sharedAB = Variant(
            exerciseId: exerciseID,
            gymAvailability: .selectedGyms,
            gymIds: [gymA, gymB],
            equipment: "Shared"
        )
        let unassigned = Variant(
            exerciseId: exerciseID,
            gymAvailability: .selectedGyms,
            gymIds: [],
            equipment: "Imported"
        )

        let all = [universal, machineA, sharedAB, unassigned]

        #expect(VariantResolver.matchingVariants(for: exerciseID, in: nil, from: all).count == 4)
        #expect(
            Set(VariantResolver.matchingVariants(for: exerciseID, in: gymA, from: all).map(\.id))
                == Set([universal.id, machineA.id, sharedAB.id])
        )
        #expect(
            Set(VariantResolver.matchingVariants(for: exerciseID, in: gymB, from: all).map(\.id))
                == Set([universal.id, sharedAB.id])
        )
        #expect(
            Set(
                VariantResolver.adoptableVariants(for: exerciseID, forGym: gymB, from: all).map(
                    \.id
                )
            ) == Set([machineA.id, unassigned.id])
        )
    }

    @Test("preselects the variant last trained on the same day, then the last one trained at all")
    func preferredVariantFollowsHistory() {
        let exerciseID = UUID()
        let gym = UUID()
        let push = UUID()
        let barbell = Variant(
            exerciseId: exerciseID,
            gymAvailability: .allGyms,
            equipment: "Barbell"
        )
        let dumbbell = Variant(
            exerciseId: exerciseID,
            gymAvailability: .allGyms,
            equipment: "Dumbbell"
        )
        let machine = Variant(
            exerciseId: exerciseID,
            gymAvailability: .selectedGyms,
            gymIds: [gym],
            equipment: "Machine"
        )
        let all = [barbell, dumbbell, machine]
        func session(
            _ variant: Variant,
            day: UUID?,
            at seconds: Double,
            sets: [WorkoutSet] = [WorkoutSet(type: .working, reps: 8)]
        ) -> WorkoutSession {
            WorkoutSession(
                trainingDayId: day,
                startedAt: Date(timeIntervalSince1970: seconds),
                exercises: [SessionExercise(variantId: variant.id, sets: sets)]
            )
        }
        func preferred(gym: UUID?, day: UUID?, _ sessions: [WorkoutSession]) -> UUID? {
            VariantResolver.preferredVariant(
                for: exerciseID,
                in: gym,
                trainingDayId: day,
                from: all,
                sessions: sessions
            )?.id
        }
        let history = [
            session(barbell, day: nil, at: 300), session(dumbbell, day: push, at: 200),
            session(machine, day: push, at: 100),
        ]

        #expect(preferred(gym: gym, day: push, history) == dumbbell.id)
        #expect(preferred(gym: gym, day: UUID(), history) == barbell.id)
        #expect(preferred(gym: gym, day: nil, history) == barbell.id)
        #expect(preferred(gym: UUID(), day: nil, [session(machine, day: nil, at: 1)]) == barbell.id)
        #expect(
            preferred(gym: gym, day: nil, [session(dumbbell, day: nil, at: 1, sets: [])])
                == machine.id
        )
        #expect(preferred(gym: gym, day: nil, []) == machine.id)
        #expect(preferred(gym: nil, day: nil, []) == barbell.id)
    }

    @Test("the history comes from the same training day, otherwise from all sessions")
    func historyFollowsTheTrainingDay() {
        let variant = UUID()
        let push = UUID()
        let legs = UUID()
        func sets(_ reps: Int, _ type: SetType = .working) -> [WorkoutSet] {
            [WorkoutSet(type: type, weight: 50, reps: reps)]
        }
        func session(_ day: UUID?, at seconds: Double, _ exercises: [SessionExercise])
            -> WorkoutSession
        {
            WorkoutSession(
                trainingDayId: day,
                startedAt: Date(timeIntervalSince1970: seconds),
                exercises: exercises
            )
        }
        func reps(_ day: UUID?, _ sessions: [WorkoutSession]) -> [[Int?]] {
            sessions.workingSetHistory(ofVariant: variant, onTrainingDay: day)
                .map { $0.map(\.reps) }
        }
        // Not in the order of their dates.
        let history = [
            session(nil, at: 400, [SessionExercise(variantId: variant, sets: sets(4))]),
            session(push, at: 200, [SessionExercise(variantId: variant, sets: sets(2))]),
            session(push, at: 100, [SessionExercise(variantId: variant, sets: sets(1))]),
            session(legs, at: 300, [SessionExercise(variantId: variant, sets: sets(3))]),
        ]

        #expect(reps(push, history) == [[1], [2]])
        #expect(reps(legs, history) == [[3]])
        #expect(reps(UUID(), history) == [[1], [2], [3], [4]])
        #expect(reps(nil, history) == [[1], [2], [3], [4]])
        #expect(reps(push, []).isEmpty)

        let withoutWorkingSets = [
            session(push, at: 500, [SessionExercise(variantId: variant, sets: sets(5, .warmUp))]),
            session(push, at: 600, [SessionExercise(variantId: UUID(), sets: sets(6))]),
        ]
        #expect(reps(push, history + withoutWorkingSets) == [[1], [2]])
        #expect(reps(push, withoutWorkingSets).isEmpty)

        let twice = session(
            push,
            at: 700,
            [
                SessionExercise(variantId: variant, sets: sets(9, .warmUp) + sets(7)),
                SessionExercise(variantId: variant, sets: sets(8)),
            ]
        )
        #expect(reps(push, history + [twice]) == [[1], [2], [7, 8]])
    }

    @Test("Variant decoding defaults omitted gymAvailability to selectedGyms")
    func variantDecodesLegacyWithoutGymAvailability() throws {
        let id = UUID()
        let exID = UUID()
        let json = """
            {
              "id": "\(id.uuidString)",
              "exerciseId": "\(exID.uuidString)",
              "equipment": "Cable",
              "weightKind": "absolute"
            }
            """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(Variant.self, from: json)
        #expect(decoded.gymAvailability == .selectedGyms)
        #expect(decoded.gymIds.isEmpty)
        #expect(decoded.baseWeight == nil)
        #expect(decoded.settings == "")
    }

    @Test(
        "a weight is unusually high only far above the reference",
        arguments: [
            (8082.5, 80, true), (160, 80, false), (160.5, 80, true),
            // Doubling a small weight is normal.
            (25, 5, false), (25.5, 5, true),
            (500, nil, false), (501, nil, true), (500, 0, false), (501, 0, true),
        ] as [(Double, Double?, Bool)]
    )
    func unusuallyHighWeight(weight: Double, reference: Double?, expected: Bool) {
        #expect(WeightMath.isUnusuallyHigh(weight, comparedTo: reference) == expected)
    }

    @Test("machineLoadBreakdown derives assisted machine setting, plates, and added total cleanly")
    func machineLoadBreakdownAllKinds() {
        let exID = UUID()

        let assisted = Variant(
            exerciseId: exID,
            equipment: "Dip Machine",
            weightKind: .assisted,
            weightStep: 2.5,
            baseWeight: 35
        )
        #expect(
            assisted.machineLoadBreakdown(forLoggedWeight: 25)
                == Variant.MachineLoadBreakdown(
                    kind: .assistedMachineSetting,
                    value: 60,
                    baseWeight: 35
                )
        )
        // Progressing load on assisted reduces assistance 25 -> 22.5, so machine pin becomes 35 + 22.5 = 57.5
        let nextAssistance = WeightMath.nextLoadWeight(
            from: 25,
            kind: .assisted,
            step: 2.5,
            availableWeights: nil
        )
        #expect(nextAssistance == 22.5)
        #expect(
            assisted.machineLoadBreakdown(forLoggedWeight: nextAssistance)
                == Variant.MachineLoadBreakdown(
                    kind: .assistedMachineSetting,
                    value: 57.5,
                    baseWeight: 35
                )
        )

        let absolute = Variant(
            exerciseId: exID,
            equipment: "Barbell",
            weightKind: .absolute,
            weightStep: 2.5,
            baseWeight: 20
        )
        #expect(
            absolute.machineLoadBreakdown(forLoggedWeight: 60)
                == Variant.MachineLoadBreakdown(kind: .additionalPlates, value: 40, baseWeight: 20)
        )
        #expect(
            absolute.machineLoadBreakdown(forLoggedWeight: 15)
                == Variant.MachineLoadBreakdown(kind: .additionalPlates, value: 0, baseWeight: 20)
        )

        let added = Variant(
            exerciseId: exID,
            equipment: "Weighted Dip",
            weightKind: .added,
            weightStep: 2.5,
            baseWeight: 2
        )
        #expect(
            added.machineLoadBreakdown(forLoggedWeight: 20)
                == Variant.MachineLoadBreakdown(kind: .totalAddedWithBase, value: 22, baseWeight: 2)
        )

        let bodyweight = Variant(
            exerciseId: exID,
            equipment: "Bar",
            weightKind: .bodyweight,
            baseWeight: 10
        )
        #expect(bodyweight.machineLoadBreakdown(forLoggedWeight: 0) == nil)

        let noBase = Variant(exerciseId: exID, equipment: "Machine", weightKind: .assisted)
        #expect(noBase.machineLoadBreakdown(forLoggedWeight: 25) == nil)

        let zeroBase = Variant(
            exerciseId: exID,
            equipment: "Machine",
            weightKind: .assisted,
            baseWeight: 0
        )
        #expect(zeroBase.baseWeight == nil)
        #expect(zeroBase.machineLoadBreakdown(forLoggedWeight: 25) == nil)
    }
}
