import Foundation

extension Array where Element: Identifiable {
    /// The elements without those whose id an earlier element already has.
    func keepingFirstOfEachId() -> [Element] {
        var seen = Set<Element.ID>()
        return filter { seen.insert($0.id).inserted }
    }
}

extension GymDataSnapshot {
    /// The same data with the first entry of every id. Only a damaged or handmade file repeats an id,
    /// and a second object under the same id would break lookups by id.
    public func keepingFirstEntryOfEachId() -> GymDataSnapshot {
        var result = self
        result.gyms = gyms.keepingFirstOfEachId()
        result.exercises = exercises.keepingFirstOfEachId()
        result.variants = variants.keepingFirstOfEachId()
        result.plans = plans.keepingFirstOfEachId()
        result.sessions = sessions.keepingFirstOfEachId()
        result.bodyWeights = bodyWeights.keepingFirstOfEachId()
        result.plannedWorkouts = plannedWorkouts.keepingFirstOfEachId()
        return result
    }
}
