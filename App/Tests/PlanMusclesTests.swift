import GymCore
import Testing

@testable import JustAnotherGymApp

@Suite("Muscles of a plan")
struct PlanMusclesTests {
    private func planned(_ muscles: [String]) -> [PlannedMuscle] {
        muscles.map { PlannedMuscle(muscle: $0, workingSets: 1, isPrimary: false) }
    }

    @Test("missing groups are those of the catalog that nothing trains, also not as secondary")
    func missingGroups() {
        #expect(
            MuscleCatalog.missing(in: planned(MuscleCatalog.all.filter { $0 != "Abs" })) == ["Abs"]
        )
        #expect(MuscleCatalog.missing(in: planned(MuscleCatalog.all)).isEmpty)
        #expect(MuscleCatalog.missing(in: []) == MuscleCatalog.all)
    }

    @Test("an own muscle group does not hide a missing one")
    func ownGroup() {
        #expect(MuscleCatalog.missing(in: planned(["Neck"])) == MuscleCatalog.all)
    }
}
