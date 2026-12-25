import Foundation
import GymCore
import Testing

@testable import JustAnotherGymApp

/// Apple Health is not part of these tests.
private struct NoHealthClient: HealthClient {
    let isAvailable = false

    func requestAccess(to feature: HealthFeature) async throws -> Bool { false }
    func write(_ workout: HealthWorkout) async throws {}
    func deleteWorkout(sessionId: UUID) async throws {}
    func write(_ entry: BodyWeightEntry) async throws {}
    func deleteBodyWeight(entryId: UUID) async throws {}
    func bodyWeights(since start: Date) async throws -> [HealthBodyWeight] { [] }
}

@Suite("Launch with the stored data")
@MainActor
struct AppLaunchTests {
    private let directory = FileManager.default.temporaryDirectory.appending(
        path: UUID().uuidString
    )
    /// Bytes that are no database.
    private let unreadable = Data(repeating: 0x2A, count: 8192)
    private let defaults: UserDefaults

    private var storeURL: URL { directory.appending(path: "test.store") }
    private var asideStoreURL: URL { directory.appending(path: "test.unreadable-1800000000.store") }
    private var draftURL: URL { directory.appending(path: "draft.json") }
    private var asideDraftURL: URL { directory.appending(path: "draft.unreadable-1800000000.json") }

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "launch-\(UUID().uuidString)"))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    private func makeLaunch() -> AppLaunch {
        let defaults = defaults
        return AppLaunch(
            storeURL: storeURL,
            userDefaults: defaults,
            draftStore: ActiveWorkoutDraftStore(fileURL: draftURL),
            now: { Date(timeIntervalSince1970: 1_800_000_000) },
            makeHealth: { HealthSync(store: $0, client: NoHealthClient(), userDefaults: defaults) }
        )
    }

    private func openStore(of launch: AppLaunch) -> GymStore? {
        if case .ready(let store, _) = launch.state { return store }
        return nil
    }

    private func failureDetails(of launch: AppLaunch) -> String? {
        if case .failed(let details) = launch.state { return details }
        return nil
    }

    private func content(of url: URL) -> Data? {
        try? Data(contentsOf: url)
    }

    @Test("data that can be read is opened and gets the standard exercises")
    func opensReadableData() {
        defer { try? FileManager.default.removeItem(at: directory) }

        let launch = makeLaunch()

        #expect(openStore(of: launch)?.snapshot.exercises.isEmpty == false)
    }

    @Test("data that cannot be read is reported and stays as it is")
    func reportsUnreadableData() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try unreadable.write(to: storeURL)

        let launch = makeLaunch()

        #expect(failureDetails(of: launch)?.isEmpty == false)
        #expect(content(of: storeURL) == unreadable)
    }

    @Test("trying again reports data that still cannot be read")
    func retryReportsUnreadableData() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try unreadable.write(to: storeURL)
        let launch = makeLaunch()

        let isOpen = launch.retry()

        #expect(!isOpen)
        #expect(failureDetails(of: launch) != nil)
        #expect(content(of: storeURL) == unreadable)
    }

    @Test("trying again opens the data once the problem is gone")
    func retryOpensData() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try unreadable.write(to: storeURL)
        let launch = makeLaunch()
        // The problem is gone.
        try FileManager.default.removeItem(at: storeURL)

        let isOpen = launch.retry()

        #expect(isOpen)
        #expect(failureDetails(of: launch) == nil)
    }

    @Test(
        "starting with empty data sets the unreadable data aside and offers the standard exercises again"
    )
    func startsWithEmptyData() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let draft = Data("workout that was running".utf8)
        try unreadable.write(to: storeURL)
        try draft.write(to: draftURL)
        OfferedStandardExercises(userDefaults: defaults)
            .insert(Set(StandardExerciseCatalog.bundled.exercises.map(\.id)))
        let launch = makeLaunch()

        let isOpen = launch.startWithEmptyData()

        #expect(isOpen)
        #expect(openStore(of: launch)?.snapshot.sessions.isEmpty == true)
        #expect(openStore(of: launch)?.snapshot.exercises.isEmpty == false)
        #expect(content(of: asideStoreURL) == unreadable)
        #expect(content(of: asideDraftURL) == draft)
        #expect(content(of: draftURL) == nil)
    }

    @Test("starting with empty data changes nothing while the data can be read")
    func keepsReadableData() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let launch = makeLaunch()
        let store = try #require(openStore(of: launch))

        launch.startWithEmptyData()

        let storeAfterwards = try #require(openStore(of: launch))
        #expect(storeAfterwards === store)
        #expect(content(of: asideStoreURL) == nil)
    }

    @Test("the copies of the data files hold the unreadable data")
    func copiesUnreadableData() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try unreadable.write(to: storeURL)
        let launch = makeLaunch()
        let copyDirectory = directory.appending(path: "copies")

        let copies = try launch.copiesOfDataFiles(in: copyDirectory)

        let copy = copyDirectory.appending(path: "just-another-gym-app-unreadable-data.store")
        #expect(copies.contains { $0.lastPathComponent == copy.lastPathComponent })
        #expect(content(of: copy) == unreadable)
    }
}
