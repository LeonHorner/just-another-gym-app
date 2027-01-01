import CoreGraphics
import Foundation
import GymCore
import Testing

@testable import JustAnotherGymApp

@MainActor
@Suite("Pinned exercises and trends")
struct PinnedVariantTests {
    private let defaults: UserDefaults
    private let store: GymStore

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "pinned-\(UUID().uuidString)"))
        store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            userDefaults: defaults
        )
    }

    private func addVariants(_ equipment: String...) -> [Variant] {
        let exercise = store.saveExercise(Exercise(name: "Bench Press"))
        return equipment.map {
            store.saveVariant(
                Variant(exerciseId: exercise.id, gymAvailability: .allGyms, equipment: $0)
            )
        }
    }

    @Test("pins keep their order, can be removed and survive a restart")
    func pinsAreStored() throws {
        let ids = addVariants("Barbell", "Machine", "Cable").map(\.id)
        ids.forEach { store.setPinned(true, variantId: $0) }
        store.setPinned(false, variantId: ids[1])
        #expect(store.pinnedVariantIds == [ids[0], ids[2]])

        let reopened = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            userDefaults: defaults
        )
        #expect(reopened.pinnedVariantIds == [ids[0], ids[2]])
    }

    @Test("combined variants stay pinned once, as the kept one")
    func mergedVariants() {
        let ids = addVariants("Barbell", "Machine", "Cable").map(\.id)
        ids.forEach { store.setPinned(true, variantId: $0) }

        #expect(store.mergeVariants([ids[0], ids[2]], into: ids[2], name: ""))

        #expect(store.pinnedVariantIds == [ids[2], ids[1]])
    }

    @Test("deleting all data removes the pins")
    func deletedData() {
        store.setPinned(true, variantId: addVariants("Barbell")[0].id)
        store.deleteAllData()
        #expect(store.pinnedVariantIds.isEmpty)
    }

    private func trend(_ metric: TrendMetric, _ values: [Double]) -> VariantTrend {
        VariantTrend(
            variantId: UUID(),
            lastTrainedAt: .distantPast,
            topSetWeight: 0,
            topSetReps: 8,
            metric: metric,
            values: values
        )
    }

    @Test("a trend shows its sign and unit, and nothing without two sessions")
    func trendChange() {
        #expect(
            AppFormatting.formatTrendChange(trend(.estimated1RM, [60, 65]), unit: .kg) == "+5 kg"
        )
        #expect(
            AppFormatting.formatTrendChange(trend(.assistance, [-20, -25]), unit: .kg) == "−5 kg"
        )
        #expect(
            AppFormatting.formatTrendChange(trend(.estimated1RM, [60, 60]), unit: .kg) == "±0 kg"
        )
        #expect(AppFormatting.formatTrendChange(trend(.estimated1RM, [60]), unit: .kg) == nil)
        #expect(
            AppFormatting.formatTrendChange(trend(.reps, [8, 11]), unit: .kg)?.hasPrefix("+3 ")
                == true
        )
    }

    @Test("the line runs from left to right with the highest value at the top")
    func sparkline() {
        let size = CGSize(width: 10, height: 20)
        #expect(
            Sparkline.points([1, 3, 2], in: size)
                == [CGPoint(x: 0, y: 20), CGPoint(x: 5, y: 0), CGPoint(x: 10, y: 10)]
        )
        #expect(
            Sparkline.points([4, 4], in: size)
                == [CGPoint(x: 0, y: 10), CGPoint(x: 10, y: 10)]
        )
        #expect(Sparkline.points([4], in: size) == [CGPoint(x: 10, y: 10)])
        #expect(Sparkline.points([], in: size).isEmpty)
    }
}
