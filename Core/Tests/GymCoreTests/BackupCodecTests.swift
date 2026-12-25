import Foundation
import Testing

@testable import GymCore

private let fixturesDirectory = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .appendingPathComponent("Fixtures")

@Suite("BackupCodec")
struct BackupCodecTests {
    @Test("a backup that holds only the fields the schema requires is imported")
    func decodesRequiredFieldsOnly() throws {
        let data = try Data(
            contentsOf: fixturesDirectory.appendingPathComponent("required-fields-only.json")
        )

        let document = try BackupCodec.decode(data)

        let exercise = try #require(document.exercises.first)
        #expect(exercise == Exercise(id: exercise.id, name: "Chest Press"))
        #expect(document.gyms.count == 1)
        #expect(document.variants.count == 1)
        #expect(document.plans.first?.versions.first?.days.first?.exercises.count == 1)
        #expect(document.sessions.first?.exercises.first?.sets.count == 1)
        #expect(document.bodyWeights.count == 1)
    }

    @Test("round-trips full snapshot including allGyms, free workout, and session supersetGroup")
    func roundTripSnapshot() throws {
        let fixedNow = Date(timeIntervalSince1970: 1_797_791_400)  // exact whole second
        let gym = Gym(name: "West Gym")
        let exercise = Exercise(
            name: "Incline Press",
            primaryMuscles: ["Chest"],
            secondaryMuscles: ["Triceps"]
        )
        let universal = Variant(
            exerciseId: exercise.id,
            gymAvailability: .allGyms,
            equipment: "Dumbbell",
            weightKind: .absolute,
            weightStep: 2
        )
        let machine = Variant(
            exerciseId: exercise.id,
            gymAvailability: .selectedGyms,
            gymIds: [gym.id],
            equipment: "Machine",
            weightKind: .assisted,
            baseWeight: 35,
            availableWeights: [41, 49, 53, 61],
            settings: "Seat 3"
        )
        let day = TrainingDay(
            name: "Push",
            exercises: [
                PlanExercise(
                    exerciseId: exercise.id,
                    sets: 3,
                    repRange: .hypertrophy,
                    restSeconds: 120
                )
            ]
        )
        let version = PlanVersion(createdAt: fixedNow, reason: "Initial", days: [day])
        let plan = Plan(name: "Upper/Lower", versions: [version])
        let freeSession = WorkoutSession(
            planVersionId: nil,
            trainingDayId: nil,
            gymId: gym.id,
            startedAt: fixedNow,
            durationSeconds: 1800,
            exercises: [
                SessionExercise(
                    variantId: machine.id,
                    supersetGroup: 2,
                    note: "Controlled",
                    sets: [
                        WorkoutSet(type: .warmUp, weight: 41, reps: 8),
                        WorkoutSet(type: .working, weight: 61, reps: 10, rir: 2),
                    ]
                )
            ]
        )

        let snapshot = GymDataSnapshot(
            weightUnit: .kg,
            gyms: [gym],
            exercises: [exercise],
            variants: [universal, machine],
            plans: [plan],
            sessions: [freeSession]
        )

        let data = try BackupCodec.export(snapshot: snapshot, exportedAt: fixedNow)
        let decoded = try BackupCodec.decode(data)

        #expect(decoded.formatVersion == ExportFormat.currentVersion)
        #expect(decoded.exportedAt == fixedNow)
        #expect(decoded.snapshot == snapshot)
    }

    @Test("ignores unknown fields and defaults omitted gymAvailability to selectedGyms")
    func fixtureWithUnknownFields() throws {
        let data = try Data(
            contentsOf: fixturesDirectory.appendingPathComponent("backup_v1_sample.json")
        )
        let decoded = try BackupCodec.decode(data)

        #expect(decoded.gyms.count == 1)
        #expect(decoded.variants.count == 2)
        #expect(decoded.variants[0].gymAvailability == .selectedGyms)
        #expect(decoded.variants[0].baseWeight == nil)
        #expect(decoded.variants[1].gymAvailability == .allGyms)
        #expect(decoded.sessions.count == 1)
        #expect(decoded.sessions[0].isFreeWorkout)
        #expect(decoded.sessions[0].exercises[0].supersetGroup == 1)
    }

    @Test("previewImport merges strictly by UUID and never matches by name")
    func uuidMergeSemantics() throws {
        let data = try Data(
            contentsOf: fixturesDirectory.appendingPathComponent("backup_v1_sample.json")
        )
        let sameIDGym = Gym(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
            name: "Renamed Local"
        )
        let sameNameDifferentID = Exercise(name: "Chest Press", primaryMuscles: ["Chest"])

        let existing = GymDataSnapshot(
            weightUnit: .lb,
            gyms: [sameIDGym],
            exercises: [sameNameDifferentID],
            sessions: [WorkoutSession(startedAt: Date(timeIntervalSince1970: 1_700_000_000))]
        )

        let preview = try BackupCodec.previewImport(data: data, existing: existing)
        #expect(preview.addedGyms.isEmpty)
        #expect(preview.skippedGymCount == 1)
        #expect(preview.addedExercises.count == 1)
        #expect(preview.addedVariants.count == 2)
        #expect(preview.addedSessions.count == 1)
        #expect(preview.warnings.isEmpty)

        let merged = BackupCodec.applyImport(preview: preview, to: existing)
        #expect(merged.gyms.count == 1)
        #expect(merged.gyms[0].name == "Renamed Local")
        #expect(merged.exercises.count == 2)
    }

    @Test("rejects unsupported formatVersion and missing formatVersion")
    func rejectsInvalidVersions() {
        let futureVersion = """
            {"formatVersion":99,"exportedAt":"2026-12-20T00:00:00Z","weightUnit":"kg"}
            """.data(using: .utf8)!
        #expect(throws: BackupError.unsupportedVersion(99)) {
            try BackupCodec.decode(futureVersion)
        }

        let missingVersion = """
            {"exportedAt":"2026-12-20T00:00:00Z","weightUnit":"kg"}
            """.data(using: .utf8)!
        #expect(throws: BackupError.missingFormatVersion) {
            try BackupCodec.decode(missingVersion)
        }
    }

    @Test("rejects malformed JSON cleanly")
    func rejectsMalformedJSON() {
        let badData = Data("not-json".utf8)
        var didThrowInvalid = false
        do {
            _ = try BackupCodec.decode(badData)
        } catch BackupError.invalidJSON {
            didThrowInvalid = true
        } catch {
            didThrowInvalid = false
        }
        #expect(didThrowInvalid)
    }
}
