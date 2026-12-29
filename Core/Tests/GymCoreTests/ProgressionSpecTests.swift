import Foundation
import Testing

@testable import GymCore

private let specRepositoryRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()  // Core/Tests/GymCoreTests
    .deletingLastPathComponent()  // Core/Tests
    .deletingLastPathComponent()  // Core
    .deletingLastPathComponent()  // repository root

private struct ProgressionCasesDocument: Decodable {
    struct VariantSpec: Decodable {
        let weightKind: WeightKind
        let weightStep: Double?
        let availableWeights: [Double]?
    }

    struct RepRangeSpec: Decodable {
        let min: Int
        let max: Int
    }

    struct BreakSpec: Decodable {
        let exerciseDays: Int
        let muscleDays: Int
    }

    struct OptionsSpec: Decodable {
        let startsAtBestSet: Bool
    }

    struct SessionSpec: Decodable {
        let sets: [WorkoutSet]
    }

    struct TargetSpec: Decodable {
        let weight: Double
        let reps: Int

        var target: SetTarget { SetTarget(weight: weight, reps: reps) }
    }

    struct ExpectedSpec: Decodable {
        let action: ProgressionAction?
        let workingWeight: Double?
        let targetReps: [Int]?
        let targetWeights: [Double]?
        let nextSetWeight: Double?
        let remainingSets: [TargetSpec]?
        let stagnation: Bool?
        let resetWeight: Double?
        let resetReps: [Int]?
    }

    struct CaseSpec: Decodable {
        let id: String
        let rule: Int
        let description: String
        let variant: VariantSpec
        let repRange: RepRangeSpec
        let plannedSets: Int
        let trainingBreak: BreakSpec?
        let options: OptionsSpec?
        let history: [SessionSpec]
        let currentSession: SessionSpec?
        let remainingSets: [TargetSpec]?
        let expected: ExpectedSpec
    }

    let formatVersion: Int
    let cases: [CaseSpec]
}

@Suite("Normative progression cases (spec/progression/cases.json)")
struct ProgressionSpecTests {
    @Test("every case in spec/progression/cases.json matches ProgressionEngine output")
    func allNormativeCasesMatch() throws {
        let url =
            specRepositoryRoot
            .appendingPathComponent("spec")
            .appendingPathComponent("progression")
            .appendingPathComponent("cases.json")
        let data = try Data(contentsOf: url)
        let document = try JSONDecoder().decode(ProgressionCasesDocument.self, from: data)
        #expect(!document.cases.isEmpty)

        for testCase in document.cases {
            let variant = Variant(
                exerciseId: UUID(),
                equipment: "Test",
                weightKind: testCase.variant.weightKind,
                weightStep: testCase.variant.weightStep,
                availableWeights: testCase.variant.availableWeights
            )
            let repRange = RepRange(min: testCase.repRange.min, max: testCase.repRange.max)

            if let currentSession = testCase.currentSession,
                let expectedNextWeight = testCase.expected.nextSetWeight
            {
                let actualNextWeight = ProgressionEngine.suggestNextSetWeight(
                    variant: variant,
                    repRange: repRange,
                    currentSessionSets: currentSession.sets
                )
                #expect(
                    actualNextWeight != nil
                        && WeightMath.areEqual(actualNextWeight!, expectedNextWeight),
                    "Case '\(testCase.id)' failed: expected nextSetWeight \(expectedNextWeight), got \(String(describing: actualNextWeight))"
                )
                if let remainingSets = testCase.remainingSets {
                    let actual = ProgressionEngine.suggestRemainingSets(
                        variant: variant,
                        repRange: repRange,
                        currentSessionSets: currentSession.sets,
                        plannedSets: remainingSets.map(\.target)
                    )
                    #expect(
                        actual == testCase.expected.remainingSets?.map(\.target),
                        "Case '\(testCase.id)' failed: got remainingSets \(String(describing: actual))"
                    )
                }
                continue
            }

            let suggestion = ProgressionEngine.suggestNextSession(
                variant: variant,
                repRange: repRange,
                plannedSets: testCase.plannedSets,
                history: testCase.history.map(\.sets),
                trainingBreak: testCase.trainingBreak.map {
                    TrainingBreak(exerciseDays: $0.exerciseDays, muscleDays: $0.muscleDays)
                },
                options: ProgressionOptions(
                    startsAtBestSet: testCase.options?.startsAtBestSet ?? true
                )
            )

            if let expectedAction = testCase.expected.action {
                #expect(
                    suggestion.action == expectedAction,
                    "Case '\(testCase.id)' failed: expected action \(expectedAction), got \(suggestion.action)"
                )
            }
            if let expectedWeight = testCase.expected.workingWeight {
                #expect(
                    suggestion.workingWeight != nil
                        && WeightMath.areEqual(suggestion.workingWeight!, expectedWeight),
                    "Case '\(testCase.id)' failed: expected workingWeight \(expectedWeight), got \(String(describing: suggestion.workingWeight))"
                )
            }
            // Without target weights in the case, every set uses the working weight.
            #expect(
                suggestion.targetWeights == testCase.expected.targetWeights,
                "Case '\(testCase.id)' failed: expected targetWeights \(String(describing: testCase.expected.targetWeights)), got \(String(describing: suggestion.targetWeights))"
            )
            if let expectedReps = testCase.expected.targetReps {
                #expect(
                    suggestion.targetReps == expectedReps,
                    "Case '\(testCase.id)' failed: expected targetReps \(expectedReps), got \(String(describing: suggestion.targetReps))"
                )
            }
            if let expectedStagnation = testCase.expected.stagnation {
                #expect(
                    suggestion.isStagnating == expectedStagnation,
                    "Case '\(testCase.id)' failed: expected stagnation \(expectedStagnation), got \(suggestion.isStagnating)"
                )
            }
            // Stagnating cases and breaks always state the reset; null means that none is suggested.
            if testCase.expected.stagnation == true || testCase.trainingBreak != nil {
                #expect(
                    suggestion.resetWeight == testCase.expected.resetWeight,
                    "Case '\(testCase.id)' failed: expected resetWeight \(String(describing: testCase.expected.resetWeight)), got \(String(describing: suggestion.resetWeight))"
                )
                #expect(
                    suggestion.resetReps == testCase.expected.resetReps,
                    "Case '\(testCase.id)' failed: expected resetReps \(String(describing: testCase.expected.resetReps)), got \(String(describing: suggestion.resetReps))"
                )
            }
        }
    }
}
