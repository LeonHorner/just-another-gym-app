import Foundation
import GymCore
import Testing

@testable import JustAnotherGymApp

@MainActor
@Suite("Optional workout column")
struct WorkoutColumnTests {
    private let defaults: UserDefaults

    init() throws {
        let name = "WorkoutColumnTests-\(UUID().uuidString)"
        defaults = try #require(UserDefaults(suiteName: name))
    }

    private func makeStore(showedRIR: Bool) throws -> GymStore {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let settings = try GymCoreMapper.fetchOrCreateSettings(in: container.mainContext)
        settings.showRIRColumn = showedRIR
        try container.mainContext.save()
        return GymStore(modelContainer: container, userDefaults: defaults)
    }

    @Test("no column is shown until one is chosen, and the choice is kept")
    func isStored() throws {
        let store = try makeStore(showedRIR: false)
        #expect(store.workoutColumn == .none)

        store.setWorkoutColumn(.tenRM)

        #expect(store.workoutColumn == .tenRM)
        #expect(try makeStore(showedRIR: false).workoutColumn == .tenRM)
    }

    @Test("the RIR column of an older version stays until something else is chosen")
    func keepsRIR() throws {
        let store = try makeStore(showedRIR: true)
        #expect(store.workoutColumn == .rir)

        store.setWorkoutColumn(.none)

        #expect(try makeStore(showedRIR: true).workoutColumn == .none)
    }

    @Test("a comparison shows the sign and the change of the 10RM or of the repetitions")
    func comparisonText() {
        func text(_ result: SetComparison.Result, _ tenRM: Double?, _ reps: Int) -> String {
            AppFormatting.formatComparison(
                SetComparison(result: result, tenRMDifference: tenRM, repsDifference: reps),
                unit: .kg
            )
        }
        let separator = AppFormatting.effectiveLocale().decimalSeparator ?? "."

        #expect(text(.better, 1.0625, -1) == "▲ +1\(separator)1")
        #expect(text(.lower, -2.0625, -3) == "▼ −2\(separator)1")
        #expect(text(.better, 0.03, 1) == "▲ +0\(separator)03")
        #expect(text(.better, nil, 1) == "▲ +1")
        #expect(text(.lower, nil, -2) == "▼ −2")
        #expect(text(.equal, -0.5, -2).hasPrefix("≈ "))
    }

    @Test("the 10RM has at most one decimal in the unit of the user")
    func tenRMText() {
        let separator = AppFormatting.effectiveLocale().decimalSeparator ?? "."

        #expect(AppFormatting.formatTenRM(60.9375, unit: .kg) == "60\(separator)9")
        #expect(AppFormatting.formatTenRM(60, unit: .lb) == "132\(separator)3")
    }
}
