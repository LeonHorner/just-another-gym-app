import Foundation
import GymCore

extension StandardExerciseCatalog {
    /// The catalog that ships with the app (`spec/standard-exercises.json`).
    static let bundled: StandardExerciseCatalog = {
        guard
            let url = Bundle.main.url(forResource: "standard-exercises", withExtension: "json"),
            let catalog = try? StandardExerciseCatalog(jsonData: Data(contentsOf: url))
        else {
            assertionFailure("standard-exercises.json is missing from the app bundle or invalid")
            return StandardExerciseCatalog(exercises: [])
        }
        return catalog
    }()
}

extension MuscleMap {
    /// The figure that ships with the app (`spec/muscle-map.json`). Nil only if the build is broken.
    static let bundled: MuscleMap? = {
        let map = Bundle.main.url(forResource: "muscle-map", withExtension: "json")
            .flatMap { try? MuscleMap(jsonData: Data(contentsOf: $0)) }
        assert(map != nil, "muscle-map.json is missing from the app bundle or invalid")
        return map
    }()
}

/// Remembers which standard exercises were offered, so that deleted ones do not come back.
struct OfferedStandardExercises {
    static let key = "library.offeredStandardExerciseIds"
    let userDefaults: UserDefaults

    var ids: Set<UUID> {
        Set((userDefaults.stringArray(forKey: Self.key) ?? []).compactMap(UUID.init(uuidString:)))
    }

    func insert(_ newIds: Set<UUID>) {
        userDefaults.set(ids.union(newIds).map(\.uuidString).sorted(), forKey: Self.key)
    }

    func reset() {
        userDefaults.removeObject(forKey: Self.key)
    }
}
