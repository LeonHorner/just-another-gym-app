import Foundation
import Testing

@testable import GymCore

@Suite("Names of variants")
struct VariantNameTests {
    private let exercise = Exercise(name: "Leg Press")

    private func variant(name: String?) -> Variant {
        Variant(exerciseId: exercise.id, equipment: "Plate Machine", name: name)
    }

    @Test(
        "a name has no spaces around it, and a blank one counts as none",
        arguments: [(" Sled 45° ", "Sled 45°"), ("  \n", nil), ("", nil), (nil, nil)]
            as [(String?, String?)]
    )
    func normalization(raw: String?, expected: String?) {
        #expect(variant(name: raw).name == expected)
    }

    @Test("a backup keeps the names and has no field for a variant without one")
    func backupRoundTrip() throws {
        let variants = [variant(name: "Sled 45°"), variant(name: nil)]
        let snapshot = GymDataSnapshot(
            weightUnit: .kg,
            exercises: [exercise],
            variants: variants
        )

        let data = try BackupCodec.export(
            snapshot: snapshot,
            exportedAt: Date(timeIntervalSince1970: 0)
        )

        #expect(try BackupCodec.decode(data).snapshot.variants == variants)
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let exported = try #require(json["variants"] as? [[String: Any]])
        #expect(exported.map { $0["name"] as? String } == ["Sled 45°", nil])
        #expect(json["formatVersion"] as? Int == 1)
    }

    @Test("a blank name in a file is dropped")
    func blankNameInFile() throws {
        let json = """
            {"id": "\(UUID())", "exerciseId": "\(UUID())", "equipment": "Machine",
             "weightKind": "absolute", "name": "  "}
            """

        let decoded = try JSONDecoder().decode(Variant.self, from: Data(json.utf8))

        #expect(decoded.name == nil)
    }

    @Test("the export for AI assistants names the device")
    func aiExport() {
        let snapshot = GymDataSnapshot(
            weightUnit: .kg,
            exercises: [exercise],
            variants: [variant(name: "Sled 45°")]
        )

        let text = AIExporter.buildExportText(
            snapshot: snapshot,
            now: Date(timeIntervalSince1970: 0)
        )

        #expect(text.contains("- Leg Press — Plate Machine “Sled 45°” ("))
    }
}
