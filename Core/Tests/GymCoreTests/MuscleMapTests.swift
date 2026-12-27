import Foundation
import Testing

@testable import GymCore

@Suite("Muscle map")
struct MuscleMapTests {
    private let map: MuscleMap
    private let spec: URL

    init() throws {
        spec = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // Core/Tests/GymCoreTests
            .deletingLastPathComponent()  // Core/Tests
            .deletingLastPathComponent()  // Core
            .deletingLastPathComponent()  // repository root
            .appendingPathComponent("spec")
        map = try MuscleMap(
            jsonData: Data(contentsOf: spec.appendingPathComponent("muscle-map.json"))
        )
    }

    @Test("shows every muscle group of the standard exercises")
    func coversStandardExercises() throws {
        let catalog = try StandardExerciseCatalog(
            jsonData: Data(contentsOf: spec.appendingPathComponent("standard-exercises.json"))
        )
        let used = Set(catalog.exercises.flatMap { $0.primaryMuscles + $0.secondaryMuscles })
        let shown = Set(map.front.muscles.keys).union(map.back.muscles.keys)

        #expect(used.subtracting(shown).isEmpty)
    }

    @Test("every outline is readable, closed and inside the figure")
    func outlinesAreValid() throws {
        for side in [map.front, map.back] {
            for outline in [side.body] + side.muscles.values {
                let segments = try #require(MuscleMap.segments(of: outline))
                #expect(segments.last == .close)
                for segment in segments {
                    switch segment {
                    case .move(let x, let y), .curve(_, _, let x, let y):
                        #expect((0...map.width).contains(x))
                        #expect((0...map.height).contains(y))
                    case .close: break
                    }
                }
            }
        }
    }

    @Test("reads move, curve and close commands")
    func readsSegments() {
        #expect(
            MuscleMap.segments(of: "M1 2Q3 4.5 5 -6ZM0 0Z") == [
                .move(x: 1, y: 2),
                .curve(controlX: 3, controlY: 4.5, x: 5, y: -6),
                .close,
                .move(x: 0, y: 0),
                .close,
            ]
        )
    }

    @Test(
        "rejects other commands and incomplete numbers",
        arguments: ["", "M1Z", "M1 2L3 4Z", "1 2", "M1 xZ", "Q1 2 3Z"]
    )
    func rejectsOtherPaths(path: String) {
        #expect(MuscleMap.segments(of: path) == nil)
    }
}
