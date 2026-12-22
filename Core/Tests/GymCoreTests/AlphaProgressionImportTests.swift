import Foundation
import Testing

@testable import GymCore

@Suite("AlphaProgressionImporter")
struct AlphaProgressionImportTests {
    @Test("parses all four weight syntaxes accurately")
    func parsesWeightSyntaxes() {
        let abs = AlphaProgressionImporter.parseWeight("67,5")
        let added = AlphaProgressionImporter.parseWeight("+12,5")
        let assisted = AlphaProgressionImporter.parseWeight("-25")
        let bw = AlphaProgressionImporter.parseWeight("+0")

        #expect(abs?.kind == .absolute && abs?.value == 67.5)
        #expect(added?.kind == .added && added?.value == 12.5)
        #expect(assisted?.kind == .assisted && assisted?.value == 25)
        #expect(bw?.kind == .bodyweight && bw?.value == 0)
    }

    @Test("parses German duration formats")
    func parsesGermanDurations() {
        #expect(AlphaProgressionImporter.parseDurationSeconds("\"1:46 Std.\"") == 6360)
        #expect(AlphaProgressionImporter.parseDurationSeconds("59 Min.") == 3540)
        #expect(AlphaProgressionImporter.parseDurationSeconds("1 Std.") == 3600)
        #expect(AlphaProgressionImporter.parseDurationSeconds("unknown") == nil)
    }

    @Test("parses synthetic plans, workouts, and custom exercises with warm-up proposal and warnings")
    func fullThreeFileImportPreviewAndFinalize() {
        let customCSV = """
        NAME;EQUIPMENT;MUSKEL;HILFSMUSKELN;ART;METRIKEN;KÖRPERGEWICHT;NOTIZEN
        Chest Press;Plate Machine;Chest;Triceps, Front Delts;Compound;Weight x Reps;No;"Seat 4<br>Grip wide"
        """

        let plansCSV = """
        "Synthetic PPL";"2026-11-01"
        Tag 1 · Push
        1. Chest Press · Plate Machine
        3 Sätze
        10 Wdh
        2. Lateral Raise · Cable · Superset 1
        3 Sätze
        12 Wdh
        """

        let workoutsCSV = """
        "Tag · Tag 1 · Woche 4 · Synthetic PPL"
        "12.12.2026 9:15"
        "1:05 Std."
        "1. Chest Press · Plate Machine · 10 Wdh"
        "Seat 4<br>Pause at bottom"
        #;KG;WDH
        1;35;10
        2;60,5;10
        3;60,5;9
        "2. Pull-Up · Bar · 8 Wdh"
        #;KG;WDH
        1;+0;8
        "3. Empty Block · Machine · 12 Wdh"
        "4. Assisted Dip · Machine · 10 Wdh"
        #;KG;WDH
        1;-20;10
        Unexpected malformed line without header
        """

        let preview = AlphaProgressionImporter.preview(
            plansCSV: plansCSV,
            workoutsCSV: workoutsCSV,
            customExercisesCSV: customCSV
        )

        #expect(preview.plans.count == 1)
        #expect(preview.plans[0].versions[0].days[0].exercises.count == 2)
        #expect(preview.plans[0].versions[0].days[0].exercises[0].repRange == .hypertrophy)
        #expect(preview.plans[0].versions[0].days[0].exercises[1].repRange == .endurance)
        #expect(preview.plans[0].versions[0].days[0].exercises[1].supersetGroup == 1)

        #expect(preview.sessions.count == 1)
        let session = preview.sessions[0]
        #expect(session.durationSeconds == 3900)
        #expect(session.gymId == nil)
        #expect(session.exercises.count == 4)
        #expect(session.exercises[2].sets.isEmpty)  // empty exercise block handled safely

        // Imported variants remain unassigned (.selectedGyms with empty gymIds).
        #expect(preview.variants.allSatisfy { $0.gymAvailability == .selectedGyms && $0.gymIds.isEmpty })

        // First set (35 vs 60.5) proposed as warm-up.
        #expect(preview.proposedWarmUps.count == 1)
        let warmUpKey = preview.proposedWarmUps[0].key
        #expect(preview.warnings.count == 1)
        #expect(session.exercises[3].sets.count == 1)

        // Confirm warm-up in finalizeImport.
        let snapshot = AlphaProgressionImporter.finalizeImport(
            preview: preview,
            confirmedWarmUpKeys: [warmUpKey]
        )
        #expect(snapshot.sessions[0].exercises[0].sets[0].type == .warmUp)
        #expect(snapshot.sessions[0].exercises[0].sets[1].type == .working)

        // Pull-Up converted to bodyweight (nil weight).
        #expect(snapshot.sessions[0].exercises[1].sets[0].weight == nil)
        let pullUpVariant = snapshot.variants.first { $0.id == snapshot.sessions[0].exercises[1].variantId }
        #expect(pullUpVariant?.weightKind == .bodyweight)

        // Assisted Dip converted to assisted.
        let dipVariant = snapshot.variants.first { $0.id == snapshot.sessions[0].exercises[3].variantId }
        #expect(dipVariant?.weightKind == .assisted)

        // Custom exercise note converted <br> to newline.
        let chestVariant = snapshot.variants.first { $0.id == snapshot.sessions[0].exercises[0].variantId }
        #expect(chestVariant?.settings == "Seat 4\nGrip wide")
    }

    @Test("loads synthetic CSV fixture files from Fixtures directory")
    func loadsSyntheticFixtures() throws {
        let fixturesURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures")
        let plansCSV = try String(contentsOf: fixturesURL.appendingPathComponent("alpha_plans.csv"), encoding: .utf8)
        let workoutsCSV = try String(contentsOf: fixturesURL.appendingPathComponent("alpha_workouts.csv"), encoding: .utf8)
        let customCSV = try String(contentsOf: fixturesURL.appendingPathComponent("alpha_custom_exercises.csv"), encoding: .utf8)

        let preview = AlphaProgressionImporter.preview(
            plansCSV: plansCSV,
            workoutsCSV: workoutsCSV,
            customExercisesCSV: customCSV
        )

        #expect(preview.plans.count == 1)
        #expect(preview.sessions.count == 1)
        #expect(preview.sessions[0].durationSeconds == 3900)
        #expect(preview.sessions[0].exercises.count == 4)
        #expect(preview.proposedWarmUps.count == 1)
        #expect(preview.warnings.count == 1)
    }

    @Test("exposes merge candidates for same exercise name with different equipment and merges cleanly")
    func variantMergeFlow() {
        let workoutsCSV = """
        "Day · Day 1 · Week 1 · Demo"
        "2026-12-10 18:00"
        "45 Min."
        "1. Chest Press · Machine A · 10 Wdh"
        #;KG;WDH
        1;60;10
        "2. Chest Press · Machine B · 10 Wdh"
        #;KG;WDH
        1;50;10
        """

        let preview = AlphaProgressionImporter.preview(workoutsCSV: workoutsCSV)
        #expect(preview.mergeCandidates.count == 1)
        let candidate = preview.mergeCandidates[0]

        let merged = AlphaProgressionImporter.finalizeImport(
            preview: preview,
            confirmedWarmUpKeys: [],
            variantMerges: [candidate.secondaryVariantId: candidate.primaryVariantId]
        )
        #expect(merged.variants.count == 1)
        #expect(merged.sessions[0].exercises.allSatisfy { $0.variantId == candidate.primaryVariantId })
    }

    @Test("decodes UTF-8, UTF-8 BOM, UTF-16, and ISO-Latin-1 CSV payloads")
    func decodesCommonCSVEncodings() throws {
        let sample = "3 Sätze\n10 Wdh"
        let utf8Data = try #require(sample.data(using: .utf8))
        #expect(AlphaProgressionImporter.decodeCSVData(utf8Data) == sample)

        var bomData = Data([0xEF, 0xBB, 0xBF])
        bomData.append(utf8Data)
        #expect(AlphaProgressionImporter.decodeCSVData(bomData) == sample)

        let utf16Data = try #require(sample.data(using: .utf16))
        #expect(AlphaProgressionImporter.decodeCSVData(utf16Data) == sample)

        let latin1Data = try #require(sample.data(using: .isoLatin1))
        #expect(AlphaProgressionImporter.decodeCSVData(latin1Data) == sample)

        #expect(AlphaProgressionImporter.decodeCSVData(Data()) == nil)
        #expect(AlphaProgressionImporter.decodeCSVData(Data("   \n  ".utf8)) == nil)
    }

    @Test("detects plans, workouts, and custom exercises CSV formats and rejects unrecognized text")
    func detectsFileKinds() {
        let custom = "NAME;EQUIPMENT;MUSKEL;HILFSMUSKELN\nPress;Machine;Chest;Triceps"
        let workouts = "Push · Tag 1 · Woche 4 · PPL\n12.12.2026, 09:15\n#;KG;WDH\n1;60;10"
        let plans = "\"Demo Plan\";\"2026-11-01\"\nTag 1\n1. Row · Cable\n3 Sätze\n8–12 Wdh"

        #expect(AlphaProgressionImporter.detectFileKind(custom) == .customExercises)
        #expect(AlphaProgressionImporter.detectFileKind(workouts) == .workouts)
        #expect(AlphaProgressionImporter.detectFileKind(plans) == .plans)
        #expect(AlphaProgressionImporter.detectFileKind("Just some random note") == nil)
    }

    @Test("handles flexible workout headers, comma dates, unnamed plan days, rep ranges, RIR, and empty bodyweight cells")
    func handlesFlexibleRealWorldFormats() {
        let plansCSV = """
        "Flexible Plan";"12.12.2026"
        Tag 1
        1. Row · Cable
        3 Sätze
        8–12 Wdh
        """

        let workoutsCSV = """
        Push · Tag 1 · Woche 4 · PPL
        12.12.2026, 09:15
        55 Min.
        1. Bench Press · Barbell · 8–12 Wdh
        #;KG;WDH;RIR
        1;80;8;2
        Freies Training
        14.12.2026, 18:30
        40 Min.
        1. Pull-Up · Bar · 10 Wdh
        #;KG;WDH
        1;;10
        """

        let preview = AlphaProgressionImporter.preview(
            plansCSV: plansCSV,
            workoutsCSV: workoutsCSV
        )

        #expect(preview.plans.count == 1)
        #expect(preview.plans[0].versions[0].days.count == 1)
        #expect(preview.plans[0].versions[0].days[0].name == "Tag 1")
        #expect(preview.plans[0].versions[0].days[0].exercises[0].repRange == RepRange(min: 8, max: 12))

        #expect(preview.sessions.count == 2)
        #expect(preview.sessions[0].exercises[0].sets[0].weight == 80)
        #expect(preview.sessions[0].exercises[0].sets[0].reps == 8)
        #expect(preview.sessions[0].exercises[0].sets[0].rir == 2)

        let pullUpSet = preview.sessions[1].exercises[0].sets[0]
        #expect(pullUpSet.weight == nil)
        #expect(pullUpSet.reps == 10)
        let pullUpVariant = preview.variants.first { $0.id == preview.sessions[1].exercises[0].variantId }
        #expect(pullUpVariant?.weightKind == .bodyweight)
        #expect(preview.warnings.isEmpty)
    }

    @Test(
        "reads date and duration from the same line as the workout title",
        arguments: [
            ("2026-01-15 8:05 Uhr", "1:15 Std.", "2026-01-15T08:05:00Z", 4500),
            ("2026-01-15 16:30 Uhr", "59 Min.", "2026-01-15T16:30:00Z", 3540),
            ("2026-01-15 8:05", "1 Std.", "2026-01-15T08:05:00Z", 3600),
            ("15.01.2026, 16:30 Uhr", "45 Min.", "2026-01-15T16:30:00Z", 2700),
        ]
    )
    func sameLineWorkoutHeader(date: String, duration: String, expectedISO: String, expectedSeconds: Int) throws {
        let workoutsCSV = """
        "Push · Tag 1 · Woche 3 · Example Plan";"\(date)";"\(duration)"
        "1. Bench Press · Machine · 10 Wdh"
        #;KG;WDH
        1;40;10
        """

        let preview = AlphaProgressionImporter.preview(workoutsCSV: workoutsCSV)

        let session = try #require(preview.sessions.first)
        #expect(preview.sessions.count == 1)
        #expect(session.startedAt == BackupCodec.parseISO8601(expectedISO))
        #expect(session.durationSeconds == expectedSeconds)
        #expect(session.exercises.count == 1)
        #expect(preview.warnings.isEmpty)
    }

    @Test("starts a new session for a custom title with date and duration on the same line")
    func sameLineCustomTitle() {
        let workoutsCSV = """
        "Push · Tag 1 · Woche 3 · Example Plan";"2026-01-15 8:05 Uhr";"1:15 Std."
        "1. Bench Press · Machine · 10 Wdh"
        #;KG;WDH
        1;40;10
        "Freies Training";"2026-01-17 16:30 Uhr";"59 Min."
        "1. Row · Cable · 10 Wdh"
        #;KG;WDH
        1;50;10
        """

        let preview = AlphaProgressionImporter.preview(workoutsCSV: workoutsCSV)

        #expect(preview.sessions.map(\.durationSeconds) == [4500, 3540])
        #expect(
            preview.sessions.map(\.startedAt) == [
                BackupCodec.parseISO8601("2026-01-15T08:05:00Z"),
                BackupCodec.parseISO8601("2026-01-17T16:30:00Z"),
            ]
        )
        #expect(preview.sessions.map(\.exercises.count) == [1, 1])
    }

    @Test("accepts the Uhr suffix when date and duration are on separate lines")
    func multiLineHeaderWithClockSuffix() {
        let workoutsCSV = """
        "Push · Tag 1 · Woche 3 · Example Plan"
        "2026-01-15 8:05 Uhr"
        "1:15 Std."
        "1. Bench Press · Machine · 10 Wdh"
        #;KG;WDH
        1;40;10
        """

        let preview = AlphaProgressionImporter.preview(workoutsCSV: workoutsCSV)

        #expect(preview.sessions.map(\.startedAt) == [BackupCodec.parseISO8601("2026-01-15T08:05:00Z")])
        #expect(preview.sessions.map(\.durationSeconds) == [4500])
        #expect(preview.warnings.isEmpty)
    }

    @Test("warns with the header line number when a workout has no readable date")
    func warnsAboutMissingDate() {
        let fallback = Date(timeIntervalSince1970: 1_800_000_000)
        let workoutsCSV = """
        "Push · Tag 1 · Woche 3 · Example Plan";"sometime";"1:15 Std."
        "1. Bench Press · Machine · 10 Wdh"
        #;KG;WDH
        1;40;10
        """

        let preview = AlphaProgressionImporter.preview(workoutsCSV: workoutsCSV, fallbackDate: fallback)

        #expect(preview.sessions.map(\.startedAt) == [fallback])
        #expect(preview.sessions.map(\.durationSeconds) == [4500])
        #expect(preview.warnings.map(\.lineNumber) == [1])
    }

    @Test("interprets workout times in the given time zone")
    func interpretsTimesInTimeZone() throws {
        let workoutsCSV = """
        "Push · Tag 1 · Woche 3 · Example Plan";"2026-01-15 8:05 Uhr";"1:15 Std."
        "1. Bench Press · Machine · 10 Wdh"
        #;KG;WDH
        1;40;10
        """

        let preview = AlphaProgressionImporter.preview(
            workoutsCSV: workoutsCSV,
            timeZone: try #require(TimeZone(identifier: "Europe/Vienna"))
        )

        #expect(preview.sessions.map(\.startedAt) == [BackupCodec.parseISO8601("2026-01-15T07:05:00Z")])
    }
}
