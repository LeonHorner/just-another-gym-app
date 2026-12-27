import Foundation
import Testing

@testable import GymCore

@Suite("Inactive gyms")
struct InactiveGymTests {
    private let active = Gym(name: "North")
    private let inactive = Gym(name: "South", isInactive: true)

    private var snapshot: GymDataSnapshot {
        GymDataSnapshot(gyms: [inactive, active])
    }

    @Test("only active gyms are offered for a new workout")
    func offeredGyms() {
        #expect(snapshot.activeGyms == [active])
    }

    @Test("a backup keeps which gyms are inactive")
    func backupRoundTrip() throws {
        let data = try BackupCodec.export(
            snapshot: snapshot,
            exportedAt: Date(timeIntervalSince1970: 0)
        )

        #expect(try BackupCodec.decode(data).snapshot.gyms == [inactive, active])
    }

    @Test("a gym in an older file is active")
    func olderFile() throws {
        let json = #"{"id": "\#(UUID())", "name": "North"}"#

        #expect(try !JSONDecoder().decode(Gym.self, from: Data(json.utf8)).isInactive)
    }

    @Test("the export for AI assistants says which gym is no longer used")
    func aiExport() {
        let text = AIExporter.buildExportText(
            snapshot: snapshot,
            now: Date(timeIntervalSince1970: 0)
        )

        #expect(text.contains("- Gym: South (no longer used)\n- Gym: North\n"))
    }
}
