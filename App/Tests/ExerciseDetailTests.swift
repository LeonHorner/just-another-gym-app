import Foundation
import GymCore
import Testing

@testable import JustAnotherGymApp

@MainActor
@Suite("Exercise details")
struct ExerciseDetailTests {
    @Test("the figure shows every muscle group of the catalog")
    func figureCoversTheCatalog() throws {
        let map = try #require(MuscleMap.bundled)

        #expect(
            Set(map.front.muscles.keys).union(map.back.muscles.keys) == Set(MuscleCatalog.all)
        )
    }

    @Test("the history is grouped by calendar month and keeps its order")
    func historyByMonth() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let variant = Variant(exerciseId: UUID(), equipment: "Machine")
        let days = [(2027, 1, 1), (2026, 12, 31), (2026, 12, 1), (2025, 12, 31)]
        let sessions = try days.map { year, month, day in
            WorkoutSession(
                startedAt: try #require(
                    calendar.date(from: DateComponents(year: year, month: month, day: day))
                ),
                exercises: [
                    SessionExercise(
                        variantId: variant.id,
                        sets: [WorkoutSet(type: .working, weight: 50, reps: 10)]
                    )
                ]
            )
        }

        let months = ExerciseHistoryView.months(
            of: sessions.exerciseHistory(of: [variant]),
            calendar: calendar
        )

        #expect(
            months.map { $0.entries.map(\.session.id) }
                == [[sessions[0].id], [sessions[1].id, sessions[2].id], [sessions[3].id]]
        )
    }

    @Test("variants with the same equipment are told apart by their gyms")
    func distinctVariantNames() throws {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { Date(timeIntervalSince1970: 1_800_000_000) }
        )
        let north = try #require(store.addGym(name: "North"))
        let exerciseId = UUID()
        let first = Variant(
            exerciseId: exerciseId,
            gymAvailability: .selectedGyms,
            gymIds: [north.id],
            equipment: "Hack Squat"
        )
        let second = Variant(
            exerciseId: exerciseId,
            gymAvailability: .allGyms,
            equipment: "Hack Squat"
        )
        let other = Variant(exerciseId: exerciseId, equipment: "Sled")
        let variants = [first, second, other]

        #expect(store.distinctName(of: first, among: variants) == "Hack Squat (North)")
        #expect(
            store.distinctName(of: second, among: variants)
                == "Hack Squat (\(String(appLocalized: "All gyms")))"
        )
        #expect(store.distinctName(of: other, among: variants) == "Sled")
    }

    @Test("a name replaces the equipment and tells variants with the same equipment apart")
    func namedVariants() throws {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { Date(timeIntervalSince1970: 1_800_000_000) }
        )
        let exerciseId = UUID()
        let named = Variant(exerciseId: exerciseId, equipment: "Hack Squat", name: "Matrix")
        let unnamed = Variant(exerciseId: exerciseId, equipment: "Hack Squat")

        #expect(store.distinctName(of: named, among: [named, unnamed]) == "Matrix")
        #expect(store.distinctName(of: unnamed, among: [named, unnamed]) == "Hack Squat")
        #expect(AppFormatting.variantDescription(named) == "Matrix · Hack Squat")
        #expect(AppFormatting.variantDescription(unnamed) == "Hack Squat")
    }

    @Test("the checklist of a gym puts machines with a gym or a name first")
    func knownMachines() {
        let library = Variant(exerciseId: UUID(), equipment: "Machine")
        let named = Variant(exerciseId: UUID(), equipment: "Machine", name: "Matrix")
        let assigned = Variant(exerciseId: UUID(), gymIds: [UUID()], equipment: "Machine")

        #expect(
            GymVariantsSheet.knownIds(in: [library, named, assigned]) == [named.id, assigned.id]
        )
    }
}
