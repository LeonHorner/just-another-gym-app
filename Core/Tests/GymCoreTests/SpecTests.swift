import Foundation
import Testing

@testable import GymCore

/// Root of the repository, derived from the location of this file:
/// Core/Tests/GymCoreTests/SpecTests.swift.
private let repositoryRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()  // Core/Tests/GymCoreTests
    .deletingLastPathComponent()  // Core/Tests
    .deletingLastPathComponent()  // Core
    .deletingLastPathComponent()  // repository root

private func specFile(_ path: String) throws -> Data {
    try Data(contentsOf: repositoryRoot.appendingPathComponent("spec").appendingPathComponent(path))
}

private struct SchemaHeader: Decodable {
    struct Properties: Decodable {
        struct Constant: Decodable {
            let const: Int
        }

        let formatVersion: Constant
    }

    let properties: Properties
}

private struct ProgressionCaseFile: Decodable {
    struct Case: Decodable {
        let id: String
        let rule: Int
        let description: String
    }

    let formatVersion: Int
    let cases: [Case]
}

@Suite("Spec files")
struct SpecTests {
    @Test("export format version matches spec/export.schema.json")
    func exportFormatVersionMatchesSchema() throws {
        let header = try JSONDecoder().decode(
            SchemaHeader.self,
            from: specFile("export.schema.json")
        )

        #expect(header.properties.formatVersion.const == ExportFormat.currentVersion)
    }

    @Test("AI plan proposal version matches spec/ai-plan-proposal.schema.json")
    func aiProposalFormatVersionMatchesSchema() throws {
        let header = try JSONDecoder().decode(
            SchemaHeader.self,
            from: specFile("ai-plan-proposal.schema.json")
        )

        #expect(header.properties.formatVersion.const == AIPlanProposal.currentFormatVersion)
    }

    @Test("progression cases have unique, non-empty ids and descriptions")
    func progressionCasesAreWellFormed() throws {
        let file = try JSONDecoder().decode(
            ProgressionCaseFile.self,
            from: specFile("progression/cases.json")
        )

        let ids = file.cases.map(\.id)
        #expect(file.formatVersion == 1)
        #expect(!ids.isEmpty)
        #expect(Set(ids).count == ids.count)
        #expect(file.cases.allSatisfy { !$0.id.isEmpty && !$0.description.isEmpty })
    }

    @Test("every progression rule has at least one case")
    func everyProgressionRuleIsCovered() throws {
        let file = try JSONDecoder().decode(
            ProgressionCaseFile.self,
            from: specFile("progression/cases.json")
        )

        let coveredRules = Set(file.cases.map(\.rule))
        #expect(coveredRules == Set(1...8))
    }
}
