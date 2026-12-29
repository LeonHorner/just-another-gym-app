import Foundation
import Testing

@testable import GymCore

@Suite("Weight units per gym")
struct WeightConversionTests {
    private let start = Date(timeIntervalSince1970: 1_700_000_000)

    private func variant(
        kind: WeightKind = .absolute,
        step: Double? = 2.5,
        base: Double? = nil,
        fixed: [Double]? = nil,
        gymIds: [UUID] = []
    ) -> Variant {
        Variant(
            exerciseId: UUID(),
            gymAvailability: gymIds.isEmpty ? .allGyms : .selectedGyms,
            gymIds: gymIds,
            equipment: "Machine",
            weightKind: kind,
            weightStep: step,
            baseWeight: base,
            availableWeights: fixed
        )
    }

    private func pounds(_ value: Double) -> Double {
        WeightUnit.lb.kilograms(fromValue: value)
    }

    private func sets(_ weight: Double, reps: [Int]) -> [WorkoutSet] {
        reps.map { WorkoutSet(type: .working, weight: weight, reps: $0) }
    }

    private func session(_ variantId: UUID, day: Int, sets: [WorkoutSet]) -> WorkoutSession {
        WorkoutSession(
            startedAt: start.addingTimeInterval(Double(day) * 86_400),
            exercises: [SessionExercise(variantId: variantId, sets: sets)]
        )
    }

    // MARK: - Conversion

    @Test(
        "shows the same weight in the other unit",
        arguments: [(80.0, 176.4), (62.5, 137.8), (0, 0), (20, 44.1)]
    )
    func kilogramsShownInPounds(kilograms: Double, expected: Double) {
        #expect(WeightUnit.lb.value(fromKilograms: kilograms) == expected)
        #expect(WeightUnit.kg.value(fromKilograms: kilograms) == kilograms)
    }

    @Test("a weight entered in pounds is about the same in kilograms")
    func poundsShownInKilograms() {
        #expect(WeightUnit.kg.value(fromKilograms: pounds(175)) == 79.38)
    }

    @Test("every weight entered in pounds is recognized and shown exactly as entered")
    func poundsSurviveStorage() {
        for quarter in 1...8000 {
            let value = Double(quarter) / 4
            #expect(WeightUnit.entryUnit(ofKilograms: pounds(value)) == .lb)
            #expect(WeightUnit.lb.value(fromKilograms: pounds(value)) == value)
        }
    }

    @Test(
        "every weight entered in kilograms is recognized as such",
        arguments: [1.25, 1.125, 56.25, 0.1, 102.3, 999.99]
    )
    func kilogramsAreRecognized(kilograms: Double) {
        #expect(WeightUnit.entryUnit(ofKilograms: kilograms) == .kg)
    }

    @Test("saving an unchanged number keeps the stored weight, a changed one replaces it")
    func unchangedNumberKeepsWeight() {
        #expect(WeightUnit.lb.kilograms(fromValue: 176.4, replacing: 80) == 80)
        #expect(WeightUnit.lb.kilograms(fromValue: 180, replacing: 80) == pounds(180))
        #expect(WeightUnit.lb.kilograms(fromValue: 180, replacing: nil) == pounds(180))
    }

    @Test(
        "steps map to the usual step of the other unit and back",
        arguments: [(2.5, 5.0), (1.25, 2.5), (5, 10), (2, 4)]
    )
    func steps(kilograms: Double, inPounds: Double) {
        #expect(WeightUnit.lb.step(fromKilograms: kilograms) == inPounds)
        #expect(WeightUnit.lb.kilograms(fromStep: inPounds) == kilograms)
        #expect(WeightUnit.kg.step(fromKilograms: kilograms) == kilograms)
    }

    @Test("a fixed weight of the other unit keeps its own value when it is chosen")
    func fixedWeightKeepsValue() {
        let stack = variant(step: nil, fixed: [5, 10, 15])
        #expect(stack.expressed(in: .lb).availableWeights == [11, 22, 33.1])
        #expect(stack.kilograms(fromValue: 22, in: .lb) == 10)
        #expect(stack.kilograms(fromValue: 25, in: .lb) == pounds(25))
    }

    @Test(
        "a weight of the other unit moves to one that can be loaded",
        arguments: [
            (80.0, 175.0),  // 176.4 lb
            (1.0, 5.0),  // never disappears
            (0, 0),
        ]
    )
    func loadable(kilograms: Double, expected: Double) {
        #expect(variant().loadableValue(ofKilograms: kilograms, in: .lb) == expected)
    }

    @Test("a weight entered in the unit stays as it is, also off the steps")
    func loadableKeepsOwnUnit() {
        #expect(variant().loadableValue(ofKilograms: 81, in: .kg) == 81)
        #expect(variant().loadableValue(ofKilograms: pounds(177), in: .lb) == 177)
        #expect(variant().loadableValue(ofKilograms: pounds(175), in: .kg) == 80)
    }

    // MARK: - Unit of a gym

    @Test("a gym uses its own unit, otherwise the default unit applies")
    func unitOfGym() {
        let own = Gym(name: "A", weightUnit: .lb)
        let following = Gym(name: "B")
        let snapshot = GymDataSnapshot(weightUnit: .kg, gyms: [own, following])

        #expect(snapshot.weightUnit(forGym: own.id) == .lb)
        #expect(snapshot.weightUnit(forGym: following.id) == .kg)
        #expect(snapshot.weightUnit(forGym: nil) == .kg)
        #expect(snapshot.weightUnit(forGym: UUID()) == .kg)
    }

    @Test("a variant uses the unit its gyms share, otherwise the default unit")
    func unitOfVariant() {
        let pound = Gym(name: "A", weightUnit: .lb)
        let kilogram = Gym(name: "B", weightUnit: .kg)
        let snapshot = GymDataSnapshot(weightUnit: .kg, gyms: [pound, kilogram])

        #expect(snapshot.weightUnit(for: variant(gymIds: [pound.id])) == .lb)
        #expect(snapshot.weightUnit(for: variant(gymIds: [pound.id, kilogram.id])) == .kg)
        #expect(snapshot.weightUnit(for: variant()) == .kg)
    }

    // MARK: - Suggestions

    @Test("in a pound gym the next weight is one pound step above the converted weight")
    func suggestionInPounds() {
        let history = [sets(80, reps: [12, 12, 12])]
        let suggestion = ProgressionEngine.suggestNextSession(
            variant: variant(),
            repRange: RepRange(min: 8, max: 12),
            plannedSets: 3,
            history: history,
            unit: .lb
        )
        #expect(suggestion.action == .increase)
        #expect(suggestion.workingWeight == pounds(180))
    }

    @Test("back in the kilogram gym the weight fits the kilogram steps again")
    func suggestionBackInKilograms() {
        let history = [sets(80, reps: [10, 10]), sets(pounds(175), reps: [10, 10])]
        let suggestion = ProgressionEngine.suggestNextSession(
            variant: variant(),
            repRange: RepRange(min: 8, max: 12),
            plannedSets: 2,
            history: history,
            unit: .kg
        )
        #expect(suggestion.action == .hold)
        #expect(suggestion.workingWeight == 80)
    }

    @Test("stagnation is noticed across units")
    func stagnationAcrossUnits() {
        let history = [
            sets(80, reps: [9, 9]), sets(pounds(175), reps: [9, 9]), sets(80, reps: [9, 9]),
        ]
        let suggestion = ProgressionEngine.suggestNextSession(
            variant: variant(),
            repRange: RepRange(min: 8, max: 12),
            plannedSets: 2,
            history: history,
            unit: .lb
        )
        #expect(suggestion.isStagnating)
        #expect(suggestion.resetWeight == pounds(155))  // 157.5 rounds down on a tie
    }

    @Test("less load in a pound gym means more assistance in pounds")
    func assistedReduction() {
        let reduced = ProgressionEngine.suggestNextSetWeight(
            variant: variant(kind: .assisted),
            repRange: RepRange(min: 8, max: 12),
            currentSessionSets: sets(pounds(50), reps: [6]),
            unit: .lb
        )
        #expect(reduced == pounds(55))
    }

    @Test("weights per set can be loaded in pounds, in the next session and after a reduction")
    func weightsPerSet() throws {
        let range = RepRange(min: 8, max: 12)
        let suggestion = ProgressionEngine.suggestNextSession(
            variant: variant(),
            repRange: range,
            plannedSets: 2,
            history: [sets(pounds(180), reps: [9]) + sets(pounds(165), reps: [9])],
            unit: .lb
        )
        #expect(suggestion.targetWeights == [pounds(180), pounds(165)])

        let remaining = ProgressionEngine.suggestRemainingSets(
            variant: variant(),
            repRange: range,
            currentSessionSets: sets(pounds(180), reps: [6]),
            plannedSets: [
                SetTarget(weight: pounds(180), reps: 7),
                SetTarget(weight: pounds(165), reps: 10),
            ],
            unit: .lb
        )
        #expect(
            remaining == [
                SetTarget(weight: pounds(175), reps: 8),
                SetTarget(weight: pounds(165), reps: 10),
            ]
        )
    }

    @Test("warm-up sets can be loaded in pounds")
    func warmUp() {
        let suggestion = ProgressionEngine.suggestWarmUpSet(
            workingWeight: pounds(175),
            variant: variant(),
            existingWarmUpCount: 0,
            unit: .lb
        )
        #expect(suggestion.weight == pounds(105))
    }

    @Test("fixed kilogram weights stay exact in a pound gym")
    func fixedWeightsSuggestion() {
        let suggestion = ProgressionEngine.suggestNextSession(
            variant: variant(step: nil, fixed: [5, 10, 15]),
            repRange: RepRange(min: 8, max: 12),
            plannedSets: 1,
            history: [sets(10, reps: [12])],
            unit: .lb
        )
        #expect(suggestion.workingWeight == 15)
    }

    // MARK: - Statistics and summary

    @Test("stagnation in statistics uses the unit of the last workout")
    func stagnatingVariantInPounds() {
        let bench = variant()
        let sessions = (0..<3).map {
            session(bench.id, day: $0, sets: sets(pounds(100), reps: [9]))
        }

        let result = StatisticsEngine.stagnatingVariants(variants: [bench], sessions: sessions)

        #expect(result.count == 1)
        #expect(result.first?.weightUnit == .lb)
        #expect(result.first?.workingWeight == pounds(100))
        #expect(result.first?.resetWeight == pounds(90))
    }

    @Test("rounding between units is neither progress nor a record")
    func noFalseImprovement() {
        let bench = variant()
        let before = session(bench.id, day: 0, sets: sets(pounds(175), reps: [10]))
        let today = session(bench.id, day: 1, sets: sets(80, reps: [10]))

        let summary = WorkoutSummaryEngine.summarize(
            today,
            sessions: [before, today],
            variants: [bench],
            unit: .kg
        )

        #expect(summary.exercises.first?.improvements == [])
        #expect(summary.tonnage == 800)
    }

    @Test("real progress in a pound gym is counted in pound steps")
    func improvementInPounds() {
        let bench = variant()
        let before = session(bench.id, day: 0, sets: sets(80, reps: [10]))
        let today = session(bench.id, day: 1, sets: sets(pounds(180), reps: [10]))

        let improvements =
            WorkoutSummaryEngine.summarize(
                today,
                sessions: [before, today],
                variants: [bench],
                unit: .lb
            ).exercises.first?.improvements ?? []

        #expect(improvements.contains(.moreWeight(from: pounds(175), to: pounds(180))))
        #expect(improvements.contains(.recordWeight(pounds(180))))
    }

    // MARK: - Backup

    private func poundBackup() -> Data {
        Data(
            """
            {
              "formatVersion": 1, "exportedAt": "2026-12-20T12:00:00Z", "weightUnit": "lb",
              "gyms": [{"id": "11111111-1111-1111-1111-111111111111", "name": "A"}],
              "exercises": [{"id": "22222222-2222-2222-2222-222222222222", "name": "Press", "primaryMuscles": [], "secondaryMuscles": [], "description": ""}],
              "variants": [{
                "id": "33333333-3333-3333-3333-333333333333", "exerciseId": "22222222-2222-2222-2222-222222222222",
                "equipment": "Machine", "weightKind": "absolute", "weightStep": 5, "baseWeight": 45
              }],
              "sessions": [{
                "id": "44444444-4444-4444-4444-444444444444", "startedAt": "2026-12-19T12:00:00Z",
                "exercises": [{
                  "variantId": "33333333-3333-3333-3333-333333333333",
                  "sets": [{"type": "working", "weight": 175, "reps": 8}, {"type": "working", "reps": 8}]
                }]
              }]
            }
            """.utf8
        )
    }

    @Test("an older export in pounds is converted and keeps pounds as the default unit")
    func olderPoundBackup() throws {
        let snapshot = try BackupCodec.decode(poundBackup()).snapshot

        #expect(snapshot.weightUnit == .lb)
        #expect(snapshot.variants[0].weightStep == 2.5)
        #expect(snapshot.variants[0].baseWeight.map(WeightUnit.lb.value(fromKilograms:)) == 45)
        #expect(snapshot.sessions[0].exercises[0].sets.map(\.weight) == [pounds(175), nil])
    }

    @Test("an export states kilograms and keeps pound weights, gym units and the default unit")
    func roundTrip() throws {
        let bench = variant()
        let snapshot = GymDataSnapshot(
            weightUnit: .lb,
            gyms: [Gym(name: "A", weightUnit: .kg), Gym(name: "B")],
            variants: [bench],
            sessions: [session(bench.id, day: 0, sets: sets(pounds(175), reps: [8]))]
        )

        let document = try BackupCodec.decode(
            BackupCodec.export(snapshot: snapshot, exportedAt: start)
        )

        #expect(document.weightUnit == .kg)
        #expect(document.defaultWeightUnit == .lb)
        #expect(document.snapshot == snapshot)
    }

    @Test("an import into logged data keeps the default unit and the unit of the imported gyms")
    func importKeepsDefaultUnit() throws {
        let existing = GymDataSnapshot(
            weightUnit: .kg,
            sessions: [WorkoutSession(startedAt: start)]
        )
        let backup = try BackupCodec.decode(poundBackup()).snapshot
        let adapted = backup.adaptingWeightUnit(to: existing)
        #expect(adapted.weightUnit == .kg)
        #expect(adapted.gyms.map(\.weightUnit) == [.lb])
    }

    @Test("an import into an app without workouts takes over the default unit")
    func importIntoEmptyApp() throws {
        let existing = GymDataSnapshot(weightUnit: .kg)
        let backup = try BackupCodec.decode(poundBackup()).snapshot
        let adapted = backup.adaptingWeightUnit(to: existing)
        #expect(adapted.weightUnit == .lb)
        #expect(adapted.gyms.map(\.weightUnit) == [nil])
    }

    // MARK: - AI export

    @Test("the AI export states weights in the default unit")
    func aiExport() {
        let press = Exercise(name: "Press")
        var bench = variant(base: 20)
        bench.exerciseId = press.id
        let text = AIExporter.buildExportText(
            snapshot: GymDataSnapshot(
                weightUnit: .lb,
                exercises: [press],
                variants: [bench],
                sessions: [session(bench.id, day: 0, sets: sets(pounds(175), reps: [8]))]
            ),
            now: start.addingTimeInterval(86_400)
        )
        #expect(text.contains("base 44.1"))
        #expect(text.contains("\"weight\":175"))
    }

    @Test("Fixed weights and base weights in pounds keep their unit and precision in a variant")
    func variantKeepsPounds() {
        let pounds = (1...1000).map { Double($0) / 2 }
        let stored = pounds.map { WeightUnit.lb.kilograms(fromValue: $0) }
        let variant = Variant(
            exerciseId: UUID(),
            equipment: "Stack",
            baseWeight: stored[88],
            availableWeights: stored
        )
        #expect(
            variant.availableWeights?.allSatisfy { WeightUnit.entryUnit(ofKilograms: $0) == .lb }
                == true
        )
        #expect(variant.expressed(in: .lb).availableWeights == pounds)
        #expect(abs((variant.baseWeight ?? 0) - stored[88]) < 1e-9)
    }

    // MARK: - Training without suggestions

    @Test("the last session is repeated set by set, and further sets repeat its last one")
    func repeatsLastSession() {
        let history = [
            sets(70, reps: [12]),
            [
                WorkoutSet(type: .warmUp, weight: 40, reps: 8),
                WorkoutSet(type: .working, weight: 80, reps: 8, rir: 1),
                WorkoutSet(type: .working, weight: 75, reps: 10),
            ],
            [WorkoutSet(type: .warmUp, weight: 45, reps: 8)],
        ]
        let expected = [
            WorkoutSet(type: .working, weight: 80, reps: 8),
            WorkoutSet(type: .working, weight: 75, reps: 10),
            WorkoutSet(type: .working, weight: 75, reps: 10),
        ]
        for plannedSets in 0...3 {
            let repeated = ProgressionEngine.repeatLastSession(
                variant: variant(),
                plannedSets: plannedSets,
                history: history,
                unit: .kg
            )
            #expect(repeated == Array(expected.prefix(plannedSets)))
        }
    }

    @Test("without history there is nothing to repeat")
    func repeatsNothingWithoutHistory() {
        let repeated = ProgressionEngine.repeatLastSession(
            variant: variant(),
            plannedSets: 3,
            history: [],
            unit: .kg
        )
        #expect(repeated.isEmpty)
    }

    @Test("a repeated weight can be loaded in the unit of the gym")
    func repeatedWeightCanBeLoaded() throws {
        for (logged, expected) in [(80.0, pounds(175)), (pounds(177.5), pounds(177.5))] {
            let repeated = ProgressionEngine.repeatLastSession(
                variant: variant(),
                plannedSets: 1,
                history: [sets(logged, reps: [8])],
                unit: .lb
            )
            let weight = try #require(repeated.first?.weight)
            #expect(abs(weight - expected) < 1e-9)
        }
    }
}
