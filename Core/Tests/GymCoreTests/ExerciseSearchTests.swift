import Foundation
import Testing

@testable import GymCore

@Suite("Exercise search")
struct ExerciseSearchTests {
    private let cityGym = UUID()
    private let homeGym = UUID()
    private let benchPress = Exercise(
        name: "Bench Press",
        primaryMuscles: ["Chest"],
        secondaryMuscles: ["Triceps"]
    )
    private let chestFly = Exercise(name: "Chest Fly", primaryMuscles: ["Chest"])
    private let pushdown = Exercise(name: "Pushdown", primaryMuscles: ["Triceps"])
    private let stretching = Exercise(name: "Stretching")

    private var exercises: [Exercise] { [stretching, pushdown, chestFly, benchPress] }

    private var variants: [Variant] {
        [
            Variant(exerciseId: benchPress.id, gymAvailability: .allGyms, equipment: "Barbell"),
            Variant(exerciseId: benchPress.id, gymIds: [homeGym], equipment: "Machine"),
            Variant(exerciseId: chestFly.id, gymIds: [cityGym], equipment: "Machine (Hall 2)"),
            Variant(exerciseId: pushdown.id, gymIds: [homeGym], equipment: "Cable"),
        ]
    }

    private func find(
        _ query: String = "",
        by filter: ExerciseFilter = ExerciseFilter(),
        excluding excludedId: UUID? = nil
    ) -> [String] {
        ExerciseSearch.filter(
            exercises,
            variants: variants,
            query: query,
            by: filter,
            excluding: excludedId,
            localizedMuscle: { ["Chest": "Brust"][$0] ?? $0 },
            equipmentType: { $0.hasPrefix("Machine") ? "Machine" : $0 }
        )
        .map(\.name)
    }

    @Test("without text and filter every exercise is listed by name")
    func everything() {
        #expect(find() == ["Bench Press", "Chest Fly", "Pushdown", "Stretching"])
        #expect(!ExerciseFilter().isActive)
    }

    @Test("the muscle filter goes by the primary muscles only")
    func muscles() {
        #expect(find(by: ExerciseFilter(muscles: ["Chest"])) == ["Bench Press", "Chest Fly"])
        #expect(find(by: ExerciseFilter(muscles: ["Triceps"])) == ["Pushdown"])
        #expect(
            find(by: ExerciseFilter(muscles: ["Chest", "Triceps"]))
                == ["Bench Press", "Chest Fly", "Pushdown"]
        )
        #expect(find(by: ExerciseFilter(muscles: ["Calves"])).isEmpty)
    }

    @Test("the equipment filter compares the type of the equipment")
    func equipment() {
        #expect(find(by: ExerciseFilter(equipment: ["Machine"])) == ["Bench Press", "Chest Fly"])
        #expect(find(by: ExerciseFilter(equipment: ["Cable"])) == ["Pushdown"])
        #expect(
            find(by: ExerciseFilter(equipment: ["Cable", "Barbell"])) == [
                "Bench Press", "Pushdown",
            ]
        )
        #expect(find(by: ExerciseFilter(equipment: ["Kettlebell"])).isEmpty)
    }

    @Test("the gym filter keeps exercises with a variant for this gym or for all gyms")
    func gym() {
        #expect(find(by: ExerciseFilter(gymId: cityGym)) == ["Bench Press", "Chest Fly"])
        #expect(find(by: ExerciseFilter(gymId: homeGym)) == ["Bench Press", "Pushdown"])
        #expect(find(by: ExerciseFilter(gymId: UUID())) == ["Bench Press"])
    }

    @Test("equipment and gym have to apply to the same variant")
    func equipmentInGym() {
        let filter = ExerciseFilter(equipment: ["Machine"], gymId: cityGym)
        #expect(find(by: filter) == ["Chest Fly"])
    }

    @Test("text and filters have to match together")
    func textAndFilter() {
        let chest = ExerciseFilter(muscles: ["Chest"])
        #expect(find("fly", by: chest) == ["Chest Fly"])
        #expect(find("triceps", by: chest) == ["Bench Press"])
        #expect(find("brust", by: ExerciseFilter(equipment: ["Barbell"])) == ["Bench Press"])
        #expect(find("pushdown", by: chest).isEmpty)
    }

    @Test("a substitute trains the same primary muscle and is another exercise")
    func substitute() {
        let filter = ExerciseFilter.substitute(for: benchPress)
        #expect(filter.isActive)
        #expect(find(by: filter, excluding: benchPress.id) == ["Chest Fly"])
        #expect(find(excluding: benchPress.id) == ["Chest Fly", "Pushdown", "Stretching"])
    }

    @Test("an exercise without muscles starts with all substitutes")
    func substituteWithoutMuscles() {
        let filter = ExerciseFilter.substitute(for: stretching)
        #expect(!filter.isActive)
        #expect(
            find(by: filter, excluding: stretching.id) == ["Bench Press", "Chest Fly", "Pushdown"]
        )
    }

    private func findVariants(
        _ query: String = "",
        by filter: ExerciseFilter = ExerciseFilter()
    ) -> [String] {
        ExerciseSearch.filterVariants(
            variants,
            exercises: exercises,
            query: query,
            by: filter,
            localizedMuscle: { ["Chest": "Brust"][$0] ?? $0 },
            describe: \.equipment,
            equipmentType: { $0.hasPrefix("Machine") ? "Machine" : $0 }
        )
        .map { variant in
            let name = exercises.first { $0.id == variant.exerciseId }?.name ?? ""
            return "\(name) \(variant.equipment)"
        }
    }

    @Test(
        "every word finds a variant by exercise, muscle or equipment",
        arguments: [
            (
                "",
                [
                    "Bench Press Barbell", "Bench Press Machine", "Chest Fly Machine (Hall 2)",
                    "Pushdown Cable",
                ]
            ),
            ("bench mach", ["Bench Press Machine"]),
            ("brust hall", ["Chest Fly Machine (Hall 2)"]),
            ("bench cable", []),
        ]
    )
    func variantsByText(query: String, expected: [String]) {
        #expect(findVariants(query) == expected)
    }

    @Test("equipment and gym narrow the variants of an exercise down")
    func variantsByFilter() {
        #expect(
            findVariants(by: ExerciseFilter(equipment: ["Machine"], gymId: homeGym))
                == ["Bench Press Machine"]
        )
        #expect(findVariants(by: ExerciseFilter(muscles: ["Triceps"])) == ["Pushdown Cable"])
    }
}
