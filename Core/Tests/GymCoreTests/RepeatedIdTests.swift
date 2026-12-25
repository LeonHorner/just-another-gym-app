import Foundation
import Testing

@testable import GymCore

@Suite("Repeated ids")
struct RepeatedIdTests {
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

    @Test("a backup that repeats ids is decoded with the first entry of each id")
    func decodeKeepsFirstEntryOfEachId() throws {
        let gym = Gym(name: "First gym")
        let exercise = Exercise(name: "First exercise")
        let variant = Variant(exerciseId: exercise.id, equipment: "Barbell")
        let plan = Plan(name: "First plan")
        let session = WorkoutSession(startedAt: fixedNow)
        let bodyWeight = BodyWeightEntry(measuredAt: fixedNow, weight: 80)
        let document = BackupDocument(
            exportedAt: fixedNow,
            weightUnit: .kg,
            gyms: [gym, Gym(id: gym.id, name: "Second gym")],
            exercises: [exercise, Exercise(id: exercise.id, name: "Second exercise")],
            variants: [
                variant, Variant(id: variant.id, exerciseId: exercise.id, equipment: "Machine"),
            ],
            plans: [plan, Plan(id: plan.id, name: "Second plan")],
            sessions: [
                session, WorkoutSession(id: session.id, startedAt: fixedNow, durationSeconds: 60),
            ],
            bodyWeights: [
                bodyWeight, BodyWeightEntry(id: bodyWeight.id, measuredAt: fixedNow, weight: 90),
            ]
        )

        let decoded = try BackupCodec.decode(BackupCodec.encode(document))

        #expect(decoded.gyms.map(\.name) == ["First gym"])
        #expect(decoded.exercises.map(\.name) == ["First exercise"])
        #expect(decoded.variants.map(\.equipment) == ["Barbell"])
        #expect(decoded.plans.map(\.name) == ["First plan"])
        #expect(decoded.sessions.map(\.durationSeconds) == [nil])
        #expect(decoded.bodyWeights.map(\.weight) == [80])
    }

    @Test("the import preview counts a repeated id once")
    func previewCountsRepeatedIdOnce() throws {
        let exercise = Exercise(name: "First exercise")
        let document = BackupDocument(
            exportedAt: fixedNow,
            weightUnit: .kg,
            exercises: [exercise, Exercise(id: exercise.id, name: "Second exercise")]
        )

        let preview = try BackupCodec.previewImport(
            data: BackupCodec.encode(document),
            existing: GymDataSnapshot()
        )

        #expect(preview.addedExercises.map(\.name) == ["First exercise"])
        #expect(preview.skippedExerciseCount == 0)
    }

    @Test("the muscle volume counts a set once when its exercise and variant exist twice")
    func muscleVolumeToleratesRepeatedIds() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let exercise = Exercise(name: "Chest Press", primaryMuscles: ["Chest"])
        let variant = Variant(exerciseId: exercise.id, equipment: "Machine")
        let session = WorkoutSession(
            startedAt: fixedNow.addingTimeInterval(-86_400),
            exercises: [
                SessionExercise(
                    variantId: variant.id,
                    sets: [WorkoutSet(type: .working, weight: 60, reps: 10)]
                )
            ]
        )

        let volumes = StatisticsEngine.muscleVolume(
            sessions: [session],
            variants: [variant, variant],
            exercises: [exercise, exercise],
            period: .week,
            now: fixedNow,
            calendar: calendar
        )

        #expect(volumes == [MuscleVolume(muscle: "Chest", workingSets: 1, tonnage: 600)])
    }

    @Test("the export for AI is built when an exercise and a variant exist twice")
    func aiExportToleratesRepeatedIds() {
        let exercise = Exercise(name: "Chest Press")
        let variant = Variant(exerciseId: exercise.id, equipment: "Machine")
        let snapshot = GymDataSnapshot(
            exercises: [exercise, exercise],
            variants: [variant, variant]
        )

        let text = AIExporter.buildExportText(snapshot: snapshot, now: fixedNow)

        #expect(text.contains("Chest Press"))
    }
}
