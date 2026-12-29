import Foundation
import GymCore

extension ExerciseSearch {
    /// Searches with the muscle names of the app language and the equipment types of the catalog.
    static func filter(
        _ exercises: [Exercise],
        variants: [Variant] = [],
        query: String,
        by filter: ExerciseFilter = ExerciseFilter(),
        excluding excludedId: UUID? = nil
    ) -> [Exercise] {
        self.filter(
            exercises,
            variants: variants,
            query: query,
            by: filter,
            excluding: excludedId,
            localizedMuscle: AppFormatting.localizedMuscle,
            equipmentType: EquipmentCatalog.baseType
        )
    }
}
