import Foundation
import Testing

@testable import GymCore

@Suite("RestDuration")
struct RestDurationTests {
    @Test(
        "the most specific rest wins: workout, plan, exercise, app",
        arguments: [
            (session: 30, plan: 60, exercise: 120, expected: 30),
            (session: 30, plan: 60, exercise: nil, expected: 30),
            (session: 30, plan: nil, exercise: 120, expected: 30),
            (session: 30, plan: nil, exercise: nil, expected: 30),
            (session: nil, plan: 60, exercise: 120, expected: 60),
            (session: nil, plan: 60, exercise: nil, expected: 60),
            (session: nil, plan: nil, exercise: 120, expected: 120),
            (session: nil, plan: nil, exercise: nil, expected: 90),
            // No rest is a choice, not a missing value.
            (session: 0, plan: 60, exercise: 120, expected: 0),
            (session: nil, plan: 0, exercise: 120, expected: 0),
            (session: nil, plan: nil, exercise: 0, expected: 0),
        ] as [(session: Int?, plan: Int?, exercise: Int?, expected: Int)]
    )
    func resolves(session: Int?, plan: Int?, exercise: Int?, expected: Int) {
        let rest = RestDuration.resolve(
            sessionOverride: session,
            planOverride: plan,
            exerciseDefault: exercise
        )
        #expect(rest == expected)
    }

    @Test("a changed default reaches plan entries without their own rest only")
    func planEntriesFollowTheExercise() {
        var press = Exercise(name: "Bench Press", defaultRestSeconds: 120)
        let entries = [nil, 60].map {
            PlanExercise(exerciseId: press.id, sets: 3, repRange: .hypertrophy, restSeconds: $0)
        }
        #expect(entries.map([press].restSeconds) == [120, 60])

        press.defaultRestSeconds = 180
        #expect(entries.map([press].restSeconds) == [180, 60])

        press.defaultRestSeconds = nil
        #expect(entries.map([press].restSeconds) == [90, 60])
        // The exercise was deleted.
        #expect(entries.map([Exercise]().restSeconds) == [90, 60])
    }

    @Test("a backup keeps the default rest, and one without it is read as unset")
    func backup() throws {
        let exercises = [
            Exercise(name: "Bench Press", defaultRestSeconds: 150), Exercise(name: "Cable Row"),
        ]
        let data = try BackupCodec.encode(
            BackupDocument(
                exportedAt: Date(timeIntervalSince1970: 1_800_000_000),
                weightUnit: .kg,
                exercises: exercises
            )
        )
        let decoded = try BackupCodec.decode(data)
        #expect(decoded.exercises == exercises)
        let json = try #require(String(data: data, encoding: .utf8))
        #expect(json.components(separatedBy: "defaultRestSeconds").count == 2)
    }
}
