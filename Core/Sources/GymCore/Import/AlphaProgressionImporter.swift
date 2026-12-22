import Foundation

/// A single warning emitted during CSV parsing without aborting import.
public struct CSVImportWarning: Sendable, Equatable, Identifiable {
    public let id: String
    public var file: String
    public var lineNumber: Int
    public var message: String

    public init(file: String, lineNumber: Int, message: String) {
        self.id = "\(file):\(lineNumber):\(message)"
        self.file = file
        self.lineNumber = lineNumber
        self.message = message
    }
}

/// Identifies a single set row inside a preview session so warm-up proposals can be toggled by key.
public struct CSVSetKey: Hashable, Sendable, Equatable {
    public var sessionId: UUID
    public var exerciseIndex: Int
    public var setIndex: Int

    public init(sessionId: UUID, exerciseIndex: Int, setIndex: Int) {
        self.sessionId = sessionId
        self.exerciseIndex = exerciseIndex
        self.setIndex = setIndex
    }
}

/// A first-set row proposed as a warm-up because its load is clearly lower than the following sets.
public struct ProposedWarmUp: Sendable, Equatable, Identifiable {
    public var id: CSVSetKey { key }
    public var key: CSVSetKey
    public var exerciseName: String
    public var sessionDate: Date
    public var firstWeight: Double
    public var followingWeight: Double

    public init(
        key: CSVSetKey,
        exerciseName: String,
        sessionDate: Date,
        firstWeight: Double,
        followingWeight: Double
    ) {
        self.key = key
        self.exerciseName = exerciseName
        self.sessionDate = sessionDate
        self.firstWeight = firstWeight
        self.followingWeight = followingWeight
    }
}

/// Suggested pair of imported variants sharing the same exercise name that a user may merge.
public struct VariantMergeCandidate: Sendable, Equatable, Identifiable {
    public var id: String { "\(primaryVariantId.uuidString)->\(secondaryVariantId.uuidString)" }
    public var exerciseName: String
    public var primaryVariantId: UUID
    public var primaryEquipment: String
    public var secondaryVariantId: UUID
    public var secondaryEquipment: String

    public init(
        exerciseName: String,
        primaryVariantId: UUID,
        primaryEquipment: String,
        secondaryVariantId: UUID,
        secondaryEquipment: String
    ) {
        self.exerciseName = exerciseName
        self.primaryVariantId = primaryVariantId
        self.primaryEquipment = primaryEquipment
        self.secondaryVariantId = secondaryVariantId
        self.secondaryEquipment = secondaryEquipment
    }
}

/// Pure preview returned by `AlphaProgressionImporter.preview(...)` before writing to storage.
public struct CSVImportPreview: Sendable, Equatable {
    public var exercises: [Exercise]
    public var variants: [Variant]
    public var plans: [Plan]
    public var sessions: [WorkoutSession]
    public var proposedWarmUps: [ProposedWarmUp]
    public var mergeCandidates: [VariantMergeCandidate]
    public var warnings: [CSVImportWarning]

    public init(
        exercises: [Exercise] = [],
        variants: [Variant] = [],
        plans: [Plan] = [],
        sessions: [WorkoutSession] = [],
        proposedWarmUps: [ProposedWarmUp] = [],
        mergeCandidates: [VariantMergeCandidate] = [],
        warnings: [CSVImportWarning] = []
    ) {
        self.exercises = exercises
        self.variants = variants
        self.plans = plans
        self.sessions = sessions
        self.proposedWarmUps = proposedWarmUps
        self.mergeCandidates = mergeCandidates
        self.warnings = warnings
    }
}

/// Identifies which of the three Alpha Progression CSV export files is being imported.
public enum CSVFileKind: String, Sendable, Equatable, CaseIterable, Identifiable {
    case plans
    case workouts
    case customExercises

    public var id: Self { self }
}

/// Pure parser and preview builder for Alpha Progression's three semicolon-separated CSV exports.
public enum AlphaProgressionImporter {
    /// Decodes raw CSV bytes across common encodings (UTF-8 with optional BOM, BOM-tagged UTF-16, Windows-1252, ISO-Latin-1).
    public static func decodeCSVData(_ data: Data) -> String? {
        guard !data.isEmpty else { return nil }
        let bytes = [UInt8](data.prefix(3))

        // Only try UTF-16 when an explicit UTF-16 BOM is present; otherwise even-length Latin-1 bytes decode as garbage CJK text.
        let candidates: [String.Encoding]
        if bytes.count >= 2 && ((bytes[0] == 0xFF && bytes[1] == 0xFE) || (bytes[0] == 0xFE && bytes[1] == 0xFF)) {
            candidates = [.utf16]
        } else {
            candidates = [.utf8, .windowsCP1252, .isoLatin1]
        }

        for encoding in candidates {
            if var decoded = String(data: data, encoding: encoding) {
                if decoded.hasPrefix("\u{FEFF}") {
                    decoded.removeFirst()
                }
                let trimmed = decoded.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    return decoded
                }
                return nil
            }
        }
        return nil
    }

    /// Best-effort detection of which Alpha Progression CSV export `csv` represents.
    public static func detectFileKind(_ csv: String) -> CSVFileKind? {
        let nonEmptyLines = normalizedLines(from: csv)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard let firstLine = nonEmptyLines.first else { return nil }
        let firstCols = splitSemicolonRow(firstLine)

        // 1. Custom exercises table header (NAME;EQUIPMENT;MUSKEL;...)
        if firstCols.count >= 2 && firstCols[0].uppercased() == "NAME" {
            let upperJoined = firstCols.map { $0.uppercased() }.joined(separator: ";")
            if firstCols[1].uppercased().contains("EQUIP")
                || upperJoined.contains("MUSKEL")
                || upperJoined.contains("MUSCLE")
            {
                return .customExercises
            }
        }

        // 2. Workouts export markers
        for (idx, line) in nonEmptyLines.enumerated() {
            let cols = splitSemicolonRow(line)
            let first = cols[0]
            if first == "#" && cols.count >= 3 {
                return .workouts
            }
            if first.hasPrefix("Day ·") || first.hasPrefix("Tag ·") {
                return .workouts
            }
            if !isNumberedExerciseLine(first)
                && first.contains(" · ")
                && (first.localizedCaseInsensitiveContains("Woche ") || first.localizedCaseInsensitiveContains("Week "))
            {
                return .workouts
            }
            if isWorkoutTitleLookahead(lineIndex: idx, lines: nonEmptyLines, first: first, cols: cols) {
                return .workouts
            }
        }

        // 3. Plans export markers
        var hasNumberedExercise = false
        for line in nonEmptyLines {
            let cols = splitSemicolonRow(line)
            let first = cols[0]
            if parsePlanDayHeader(first) != nil {
                return .plans
            }
            if parseLeadingCount(first, matchingAny: ["sätze", "satz", "sets", "set"]) != nil {
                return .plans
            }
            if isNumberedExerciseLine(first) {
                hasNumberedExercise = true
            }
        }
        if firstCols.count >= 2 && parseFlexibleDate(firstCols[1]) != nil && hasNumberedExercise {
            return .plans
        }

        return nil
    }

    /// Parses any combination of the three optional CSV files and builds a preview model.
    /// Imported variants default to `gymAvailability: .selectedGyms` with empty `gymIds` (unassigned).
    /// The export has no time zone; `timeZone` is the zone its dates and times are read in.
    public static func preview(
        plansCSV: String? = nil,
        workoutsCSV: String? = nil,
        customExercisesCSV: String? = nil,
        defaultWeightUnit: WeightUnit = .kg,
        fallbackDate: Date = Date(timeIntervalSince1970: 0),
        timeZone: TimeZone = .gmt
    ) -> CSVImportPreview {
        var builder = ImportBuilder()

        if let customExercisesCSV, !customExercisesCSV.isEmpty {
            parseCustomExercises(customExercisesCSV, into: &builder)
        }
        if let plansCSV, !plansCSV.isEmpty {
            parsePlans(plansCSV, fallbackDate: fallbackDate, timeZone: timeZone, into: &builder)
        }
        if let workoutsCSV, !workoutsCSV.isEmpty {
            parseWorkouts(workoutsCSV, fallbackDate: fallbackDate, timeZone: timeZone, into: &builder)
        }

        let mergeCandidates = computeMergeCandidates(
            exercises: builder.exercises,
            variants: builder.variants
        )

        return CSVImportPreview(
            exercises: builder.exercises,
            variants: builder.variants,
            plans: builder.plans,
            sessions: builder.sessions,
            proposedWarmUps: builder.proposedWarmUps,
            mergeCandidates: mergeCandidates,
            warnings: builder.warnings
        )
    }

    /// Applies the user's confirmed warm-up selections and optional variant merges (mapping
    /// `secondaryVariantId -> primaryVariantId`) into a clean `GymDataSnapshot`.
    public static func finalizeImport(
        preview: CSVImportPreview,
        confirmedWarmUpKeys: Set<CSVSetKey>,
        variantMerges: [UUID: UUID] = [:],
        weightUnit: WeightUnit = .kg
    ) -> GymDataSnapshot {
        let sessions: [WorkoutSession] = preview.sessions.map { session in
            var copy = session
            copy.exercises = session.exercises.enumerated().map { exIndex, sessionEx in
                var exCopy = sessionEx
                exCopy.variantId = resolveMergeTarget(sessionEx.variantId, merges: variantMerges)
                exCopy.sets = sessionEx.sets.enumerated().map { setIndex, set in
                    let key = CSVSetKey(
                        sessionId: session.id,
                        exerciseIndex: exIndex,
                        setIndex: setIndex
                    )
                    if confirmedWarmUpKeys.contains(key) {
                        var updated = set
                        updated.type = .warmUp
                        return updated
                    }
                    return set
                }
                return exCopy
            }
            return copy
        }

        let removedVariantIDs = Set(variantMerges.keys)
        let variants = preview.variants.filter { !removedVariantIDs.contains($0.id) }

        return GymDataSnapshot(
            weightUnit: weightUnit,
            gyms: [],
            exercises: preview.exercises,
            variants: variants,
            plans: preview.plans,
            sessions: sessions
        )
    }

    /// Parses a single CSV line using semicolon separators and optional double-quoted fields.
    public static func splitSemicolonRow(_ rawLine: String) -> [String] {
        var fields: [String] = []
        var current = ""
        var inQuotes = false
        let chars = Array(rawLine)
        var i = 0

        while i < chars.count {
            let ch = chars[i]
            if ch == "\"" {
                if inQuotes && i + 1 < chars.count && chars[i + 1] == "\"" {
                    current.append("\"")
                    i += 2
                    continue
                }
                inQuotes.toggle()
            } else if ch == ";" && !inQuotes {
                fields.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(ch)
            }
            i += 1
        }
        fields.append(current.trimmingCharacters(in: .whitespaces))
        return fields
    }

    /// Parses an Alpha Progression weight string into `(WeightKind, numericValue)`.
    /// Plain number → `.absolute`, `+x` → `.added`, `-x` → `.assisted`, `+0` → `.bodyweight`.
    public static func parseWeight(_ raw: String) -> (kind: WeightKind, value: Double)? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let kind: WeightKind
        let numberPart: String
        if trimmed.hasPrefix("+") {
            numberPart = String(trimmed.dropFirst())
            guard let parsed = parseDecimal(numberPart) else { return nil }
            kind = WeightMath.areEqual(parsed, 0) ? .bodyweight : .added
            return (kind, abs(parsed))
        } else if trimmed.hasPrefix("-") {
            numberPart = String(trimmed.dropFirst())
            guard let parsed = parseDecimal(numberPart) else { return nil }
            return (.assisted, abs(parsed))
        } else {
            guard let parsed = parseDecimal(trimmed) else { return nil }
            kind = .absolute
            return (kind, max(0, parsed))
        }
    }

    /// Parses German duration strings such as `1:46 Std.`, `59 Min.`, or `1 Std.` into seconds.
    public static func parseDurationSeconds(_ raw: String) -> Int? {
        let cleaned = raw
            .replacingOccurrences(of: "\"", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty { return nil }

        let tokens = cleaned.split(separator: " ")
        guard let first = tokens.first else { return nil }
        let unit = tokens.dropFirst().joined(separator: " ").lowercased()

        if first.contains(":") {
            let parts = first.split(separator: ":").compactMap { Int($0) }
            guard parts.count == 2 else { return nil }
            return parts[0] * 3600 + parts[1] * 60
        }
        guard let value = Int(first) else { return nil }
        if unit.hasPrefix("std") || unit.hasPrefix("h") {
            return value * 3600
        }
        if unit.hasPrefix("min") || unit.hasPrefix("m") {
            return value * 60
        }
        return nil
    }

    /// Parses a decimal number accepting either comma (`,`) or dot (`.`) as the decimal separator.
    public static func parseDecimal(_ raw: String) -> Double? {
        let normalized = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        return Double(normalized)
    }

    // MARK: - Internal builder

    private struct ImportBuilder {
        var exercises: [Exercise] = []
        var variants: [Variant] = []
        var plans: [Plan] = []
        var sessions: [WorkoutSession] = []
        var proposedWarmUps: [ProposedWarmUp] = []
        var warnings: [CSVImportWarning] = []

        private var exerciseIndexByKey: [String: Int] = [:]
        private var variantIndexByKey: [String: Int] = [:]

        mutating func upsertExercise(
            name: String,
            primaryMuscles: [String] = [],
            secondaryMuscles: [String] = []
        ) -> UUID {
            let key = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if let existingIndex = exerciseIndexByKey[key] {
                if exercises[existingIndex].primaryMuscles.isEmpty && !primaryMuscles.isEmpty {
                    exercises[existingIndex].primaryMuscles = primaryMuscles
                }
                if exercises[existingIndex].secondaryMuscles.isEmpty && !secondaryMuscles.isEmpty {
                    exercises[existingIndex].secondaryMuscles = secondaryMuscles
                }
                return exercises[existingIndex].id
            }
            let exercise = Exercise(
                name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                primaryMuscles: primaryMuscles,
                secondaryMuscles: secondaryMuscles
            )
            exerciseIndexByKey[key] = exercises.count
            exercises.append(exercise)
            return exercise.id
        }

        mutating func upsertVariant(
            exerciseId: UUID,
            exerciseName: String,
            equipment: String,
            weightKind: WeightKind = .absolute,
            settings: String? = nil
        ) -> UUID {
            let normalizedEquip = equipment.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = "\(exerciseName.lowercased())::\(normalizedEquip.lowercased())"
            if let existingIndex = variantIndexByKey[key] {
                if variants[existingIndex].weightKind == .absolute && weightKind != .absolute {
                    variants[existingIndex].weightKind = weightKind
                }
                if let settings, !settings.isEmpty, variants[existingIndex].settings.isEmpty {
                    variants[existingIndex].settings = settings
                }
                return variants[existingIndex].id
            }
            let variant = Variant(
                exerciseId: exerciseId,
                gymAvailability: .selectedGyms,
                gymIds: [],
                equipment: normalizedEquip.isEmpty ? "Standard" : normalizedEquip,
                weightKind: weightKind,
                weightStep: 2.5,
                settings: settings ?? ""
            )
            variantIndexByKey[key] = variants.count
            variants.append(variant)
            return variant.id
        }

        mutating func appendNote(_ note: String, toVariant variantId: UUID) {
            guard !note.isEmpty, let index = variants.firstIndex(where: { $0.id == variantId }) else {
                return
            }
            if variants[index].settings.isEmpty {
                variants[index].settings = note
            }
        }

        mutating func setWeightKind(_ kind: WeightKind, forVariant variantId: UUID) {
            guard kind != .absolute, let index = variants.firstIndex(where: { $0.id == variantId }) else {
                return
            }
            variants[index].weightKind = kind
        }
    }

    // MARK: - Section parsers

    private static func normalizedLines(from csv: String) -> [String] {
        var text = csv
        if text.hasPrefix("\u{FEFF}") {
            text.removeFirst()
        }
        return text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
    }

    private static func cleanNote(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "<br/>", with: "\n", options: .caseInsensitive)
            .replacingOccurrences(of: "<br />", with: "\n", options: .caseInsensitive)
            .replacingOccurrences(of: "<br>", with: "\n", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func parseCustomExercises(_ csv: String, into builder: inout ImportBuilder) {
        let lines = normalizedLines(from: csv)
        for (offset, rawLine) in lines.enumerated() {
            let lineNo = offset + 1
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            let cols = splitSemicolonRow(trimmed)
            if cols.first?.uppercased() == "NAME" { continue }
            guard cols.count >= 2, !cols[0].isEmpty else {
                builder.warnings.append(
                    CSVImportWarning(file: "custom_exercises", lineNumber: lineNo, message: "Unrecognized row: \(trimmed)")
                )
                continue
            }

            let name = cols[0]
            let equipment = cols[1]
            let primary = cols.count > 2
                ? cols[2].split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                : []
            let secondary = cols.count > 3
                ? cols[3].split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                : []
            let note = cols.count > 7 ? cleanNote(cols[7]) : ""

            let exID = builder.upsertExercise(name: name, primaryMuscles: primary, secondaryMuscles: secondary)
            _ = builder.upsertVariant(
                exerciseId: exID,
                exerciseName: name,
                equipment: equipment,
                settings: note
            )
        }
    }

    private static func parsePlans(_ csv: String, fallbackDate: Date, timeZone: TimeZone, into builder: inout ImportBuilder) {
        let lines = normalizedLines(from: csv)
        var currentPlanName: String?
        var currentPlanDate: Date = fallbackDate
        var currentDays: [TrainingDay] = []
        var currentDay: TrainingDay?
        var pendingExerciseId: UUID?
        var pendingSets: Int = 3
        var pendingSuperset: Int?

        func flushExercise() {
            guard let exId = pendingExerciseId, var day = currentDay else { return }
            day.exercises.append(
                PlanExercise(
                    exerciseId: exId,
                    sets: max(1, pendingSets),
                    repRange: .hypertrophy,
                    supersetGroup: pendingSuperset
                )
            )
            currentDay = day
            pendingExerciseId = nil
            pendingSets = 3
            pendingSuperset = nil
        }

        func flushDay() {
            flushExercise()
            if let day = currentDay {
                currentDays.append(day)
                currentDay = nil
            }
        }

        func flushPlan() {
            flushDay()
            if let name = currentPlanName {
                let version = PlanVersion(
                    createdAt: currentPlanDate,
                    reason: "Imported from CSV",
                    days: currentDays
                )
                builder.plans.append(Plan(name: name, versions: [version]))
                currentPlanName = nil
                currentDays = []
            }
        }

        for (offset, rawLine) in lines.enumerated() {
            let lineNo = offset + 1
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            let cols = splitSemicolonRow(trimmed)
            let unquoted = cols[0].trimmingCharacters(in: .whitespaces)

            // Day line: "Day 1 · Push", "Tag 1 · Push", "Day 1", or "Tag 1"
            if let dayName = parsePlanDayHeader(unquoted) {
                flushDay()
                currentDay = TrainingDay(name: dayName)
                continue
            }

            // Numbered exercise line: "1. Chest Press · Machine [· Superset 1]"
            if isNumberedExerciseLine(unquoted) {
                flushExercise()
                let parsed = parseExerciseHeader(unquoted)
                let exID = builder.upsertExercise(name: parsed.name)
                _ = builder.upsertVariant(exerciseId: exID, exerciseName: parsed.name, equipment: parsed.equipment)
                pendingExerciseId = exID
                pendingSuperset = parsed.supersetGroup
                continue
            }

            // Sets line: "3 Sätze" / "3 sets"
            if let sets = parseLeadingCount(unquoted, matchingAny: ["sätze", "satz", "sets", "set"]) {
                pendingSets = sets
                continue
            }

            // Reps line: "10 Wdh", "10 Wdh.", "10 reps", "8-12 Wdh", or "8–12 reps"
            if let repRange = parsePlanRepRange(unquoted) {
                if let exId = pendingExerciseId, var day = currentDay {
                    day.exercises.append(
                        PlanExercise(
                            exerciseId: exId,
                            sets: max(1, pendingSets),
                            repRange: repRange,
                            supersetGroup: pendingSuperset
                        )
                    )
                    currentDay = day
                    pendingExerciseId = nil
                    pendingSets = 3
                    pendingSuperset = nil
                }
                continue
            }

            // Plan header: "Name;Date"
            if cols.count >= 2 && !unquoted.isEmpty {
                flushPlan()
                currentPlanName = unquoted
                currentPlanDate = parseFlexibleDate(cols[1], timeZone: timeZone) ?? fallbackDate
                continue
            }

            builder.warnings.append(
                CSVImportWarning(file: "plans", lineNumber: lineNo, message: "Skipped unrecognized line: \(trimmed)")
            )
        }

        flushPlan()
    }

    private static func parseWorkouts(_ csv: String, fallbackDate: Date, timeZone: TimeZone, into builder: inout ImportBuilder) {
        let lines = normalizedLines(from: csv)

        struct PendingExercise {
            var variantId: UUID
            var name: String
            var supersetGroup: Int?
            var note: String?
            var sets: [WorkoutSet]
        }

        var currentDate: Date?
        var currentDuration: Int?
        var currentHeaderLine = 0
        var currentExercises: [PendingExercise] = []
        var activeSessionId: UUID?
        var inSetTable = false
        var activeTableIsCardio = false
        var activeTableHasRIR = false

        func flushSession() {
            guard let sessionId = activeSessionId else { return }
            if currentDate == nil {
                builder.warnings.append(
                    CSVImportWarning(
                        file: "workouts",
                        lineNumber: currentHeaderLine,
                        message: "Workout without a readable date; the import date is used"
                    )
                )
            }
            let sessionDate = currentDate ?? fallbackDate
            let finalizedExercises: [SessionExercise] = currentExercises.enumerated().map { exIndex, pending in
                // Propose first set as warm-up when clearly lighter than the following working set.
                if pending.sets.count >= 2,
                    let w0 = pending.sets[0].weight,
                    let w1 = pending.sets[1].weight,
                    w0 > 0, w1 > 0,
                    w0 < w1 * 0.75
                {
                    let key = CSVSetKey(sessionId: sessionId, exerciseIndex: exIndex, setIndex: 0)
                    builder.proposedWarmUps.append(
                        ProposedWarmUp(
                            key: key,
                            exerciseName: pending.name,
                            sessionDate: sessionDate,
                            firstWeight: w0,
                            followingWeight: w1
                        )
                    )
                }
                return SessionExercise(
                    variantId: pending.variantId,
                    supersetGroup: pending.supersetGroup,
                    note: pending.note,
                    sets: pending.sets
                )
            }

            builder.sessions.append(
                WorkoutSession(
                    id: sessionId,
                    planVersionId: nil,
                    trainingDayId: nil,
                    gymId: nil,
                    startedAt: sessionDate,
                    durationSeconds: currentDuration,
                    exercises: finalizedExercises
                )
            )
            activeSessionId = nil
            currentExercises = []
            currentDuration = nil
            inSetTable = false
            activeTableIsCardio = false
            activeTableHasRIR = false
        }

        for (offset, rawLine) in lines.enumerated() {
            let lineNo = offset + 1
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            let cols = splitSemicolonRow(trimmed)
            let first = cols[0]

            // Session header: "Day · Day 1 · Week 1 · Plan", "Push · Tag 1 · Woche 4 · PPL",
            // or any session title with a date in the next column or on the next line.
            if isWorkoutSessionHeader(lineIndex: offset, lines: lines, first: first, cols: cols) {
                flushSession()
                activeSessionId = UUID()
                currentHeaderLine = lineNo
                currentDate = cols.dropFirst().lazy.compactMap { parseFlexibleDate($0, timeZone: timeZone) }.first
                currentDuration = cols.dropFirst().lazy.compactMap(parseDurationSeconds).first
                inSetTable = false
                activeTableIsCardio = false
                activeTableHasRIR = false
                continue
            }

            // Table column headers (#;KG;WDH, #;KG;WDH;RIR, #;KM;MIN., etc.)
            if first == "#" {
                inSetTable = true
                let upperCols = cols.map { $0.uppercased() }
                activeTableIsCardio = upperCols.contains { $0 == "KM" || $0 == "MI" || $0.hasPrefix("MIN") }
                activeTableHasRIR = cols.count >= 4 && upperCols[3] == "RIR"
                continue
            }

            // Set row: "1;60,5;10", "1;;10" (bodyweight), "1;60,5;10;2" (with RIR), or cardio "1;2,5;15"
            if let _ = Int(first), cols.count >= 3, activeSessionId != nil, !currentExercises.isEmpty {
                let lastIdx = currentExercises.count - 1
                let parsedRIR: Int? = {
                    guard activeTableHasRIR, cols.count >= 4, let value = Int(cols[3]), (0...10).contains(value) else {
                        return nil
                    }
                    return value
                }()
                if activeTableIsCardio, let distance = parseDecimal(cols[1]), let minutes = parseDecimal(cols[2]) {
                    currentExercises[lastIdx].sets.append(
                        WorkoutSet(
                            type: .working,
                            distanceMeters: WeightMath.normalized(distance * 1000.0),
                            durationSeconds: Int((minutes * 60.0).rounded())
                        )
                    )
                } else if !activeTableIsCardio, (cols[1].isEmpty || cols[1] == "-"), let reps = Int(cols[2]) {
                    builder.setWeightKind(.bodyweight, forVariant: currentExercises[lastIdx].variantId)
                    currentExercises[lastIdx].sets.append(
                        WorkoutSet(type: .working, weight: nil, reps: reps, rir: parsedRIR)
                    )
                } else if let parsedWeight = parseWeight(cols[1]), let reps = Int(cols[2]) {
                    builder.setWeightKind(parsedWeight.kind, forVariant: currentExercises[lastIdx].variantId)
                    let weightValue: Double? = parsedWeight.kind == .bodyweight ? nil : parsedWeight.value
                    currentExercises[lastIdx].sets.append(
                        WorkoutSet(type: .working, weight: weightValue, reps: reps, rir: parsedRIR)
                    )
                } else if let distance = parseDecimal(cols[1]), let minutes = parseDecimal(cols[2]) {
                    currentExercises[lastIdx].sets.append(
                        WorkoutSet(
                            type: .working,
                            distanceMeters: WeightMath.normalized(distance * 1000.0),
                            durationSeconds: Int((minutes * 60.0).rounded())
                        )
                    )
                } else {
                    builder.warnings.append(
                        CSVImportWarning(file: "workouts", lineNumber: lineNo, message: "Malformed set row: \(trimmed)")
                    )
                }
                continue
            }

            // Session date line (check before numbered exercise headers so dd.MM.yyyy is never misread)
            if activeSessionId != nil, currentExercises.isEmpty, let date = parseFlexibleDate(first, timeZone: timeZone) {
                currentDate = date
                continue
            }

            // Session duration line
            if activeSessionId != nil, currentExercises.isEmpty, let seconds = parseDurationSeconds(first) {
                currentDuration = seconds
                continue
            }

            // Exercise header: "1. Chest Press · Machine · 10 Wdh [· Superset 1] [· 1 Dropset]"
            if isNumberedExerciseLine(first), activeSessionId != nil {
                let parsed = parseExerciseHeader(first)
                let exID = builder.upsertExercise(name: parsed.name)
                let varID = builder.upsertVariant(
                    exerciseId: exID,
                    exerciseName: parsed.name,
                    equipment: parsed.equipment
                )
                currentExercises.append(
                    PendingExercise(
                        variantId: varID,
                        name: parsed.name,
                        supersetGroup: parsed.supersetGroup,
                        note: nil,
                        sets: []
                    )
                )
                inSetTable = false
                activeTableIsCardio = false
                activeTableHasRIR = false
                continue
            }

            // Optional exercise note line (only before the set table header)
            if activeSessionId != nil, !currentExercises.isEmpty, !inSetTable, cols.count == 1 {
                let note = cleanNote(first)
                let lastIdx = currentExercises.count - 1
                if !note.isEmpty {
                    currentExercises[lastIdx].note = note
                    builder.appendNote(note, toVariant: currentExercises[lastIdx].variantId)
                }
                continue
            }

            builder.warnings.append(
                CSVImportWarning(file: "workouts", lineNumber: lineNo, message: "Skipped unrecognized line: \(trimmed)")
            )
        }

        flushSession()
    }

    private static func isWorkoutSessionHeader(
        lineIndex: Int,
        lines: [String],
        first: String,
        cols: [String]
    ) -> Bool {
        if first.hasPrefix("Day ·") || first.hasPrefix("Tag ·") {
            return true
        }
        if !isNumberedExerciseLine(first)
            && first.contains(" · ")
            && (first.localizedCaseInsensitiveContains("Woche ")
                || first.localizedCaseInsensitiveContains("Week ")
                || first.localizedCaseInsensitiveContains("Tag ")
                || first.localizedCaseInsensitiveContains("Day "))
        {
            return true
        }
        if cols.count >= 2, isCustomWorkoutTitle(first), parseFlexibleDate(cols[1]) != nil {
            return true
        }
        return isWorkoutTitleLookahead(lineIndex: lineIndex, lines: lines, first: first, cols: cols)
    }

    private static func isCustomWorkoutTitle(_ first: String) -> Bool {
        !first.isEmpty
            && first != "#"
            && !isNumberedExerciseLine(first)
            && Int(first) == nil
            && parseFlexibleDate(first) == nil
            && parseDurationSeconds(first) == nil
    }

    private static func isWorkoutTitleLookahead(
        lineIndex: Int,
        lines: [String],
        first: String,
        cols: [String]
    ) -> Bool {
        guard cols.count == 1, isCustomWorkoutTitle(first) else { return false }

        var nextIdx = lineIndex + 1
        while nextIdx < lines.count {
            let candidate = lines[nextIdx].trimmingCharacters(in: .whitespaces)
            if candidate.isEmpty {
                nextIdx += 1
                continue
            }
            let nextCols = splitSemicolonRow(candidate)
            guard let nextFirst = nextCols.first else { return false }
            return parseFlexibleDate(nextFirst) != nil
        }
        return false
    }

    private static func parsePlanDayHeader(_ line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("Day ") || trimmed.hasPrefix("Tag ") else { return nil }
        if trimmed.contains("·") {
            let parts = trimmed.components(separatedBy: "·").map { $0.trimmingCharacters(in: .whitespaces) }
            let dayName = parts.dropFirst().joined(separator: " · ")
            return dayName.isEmpty ? trimmed : dayName
        }
        let remainder = trimmed
            .dropFirst(4)
            .trimmingCharacters(in: .whitespaces)
        if !remainder.isEmpty && remainder.allSatisfy(\.isNumber) {
            return trimmed
        }
        return nil
    }

    private static func parsePlanRepRange(_ line: String) -> RepRange? {
        let lower = line.lowercased().trimmingCharacters(in: .whitespaces)
        guard lower.contains("wdh") || lower.contains("rep") else { return nil }
        guard let firstToken = lower.split(separator: " ").first else { return nil }
        let token = String(firstToken)
            .replacingOccurrences(of: "–", with: "-")
            .replacingOccurrences(of: "—", with: "-")
        if token.contains("-") {
            let bounds = token.split(separator: "-").compactMap { Int($0) }
            if bounds.count == 2, bounds[0] > 0, bounds[1] >= bounds[0] {
                return RepRange(min: bounds[0], max: bounds[1])
            }
        }
        if let reps = Int(token), reps > 0 {
            return RepRange.preset(forTargetReps: reps)
        }
        return nil
    }

    private static func isNumberedExerciseLine(_ line: String) -> Bool {
        guard let dotIndex = line.firstIndex(of: ".") else { return false }
        let prefix = line[..<dotIndex]
        let afterDot = line.index(after: dotIndex)
        guard !prefix.isEmpty, prefix.allSatisfy(\.isNumber), afterDot < line.endIndex else {
            return false
        }
        return line[afterDot] == " "
    }

    private static func parseExerciseHeader(_ line: String) -> (name: String, equipment: String, supersetGroup: Int?) {
        let withoutIndex: String
        if let dot = line.firstIndex(of: ".") {
            withoutIndex = line[line.index(after: dot)...].trimmingCharacters(in: .whitespaces)
        } else {
            withoutIndex = line
        }
        let segments = withoutIndex
            .components(separatedBy: "·")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        let name = segments.first ?? withoutIndex
        let equipment = segments.count >= 2 ? segments[1] : "Standard"
        var superset: Int?
        for seg in segments.dropFirst(2) {
            let lower = seg.lowercased()
            if lower.hasPrefix("superset") {
                let digits = seg.filter(\.isNumber)
                superset = Int(digits)
            }
        }
        return (name, equipment, superset)
    }

    private static func parseLeadingCount(_ line: String, matchingAny keywords: [String]) -> Int? {
        let lower = line.lowercased()
        guard keywords.contains(where: { lower.contains($0) }) else { return nil }
        let parts = lower.split(separator: " ")
        guard let first = parts.first else { return nil }
        return Int(first)
    }

    private static func parseFlexibleDate(_ raw: String, timeZone: TimeZone = .gmt) -> Date? {
        var cleaned = raw
            .replacingOccurrences(of: "\"", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        // German exports append "Uhr" to the time ("2026-01-15 8:05 Uhr").
        if cleaned.lowercased().hasSuffix(" uhr") {
            cleaned = cleaned.dropLast(4).trimmingCharacters(in: .whitespaces)
        }
        let patterns = [
            "yyyy-MM-dd, H:mm",
            "yyyy-MM-dd, HH:mm",
            "yyyy-MM-dd H:mm",
            "yyyy-MM-dd HH:mm",
            "yyyy-MM-dd",
            "dd.MM.yyyy, H:mm",
            "dd.MM.yyyy, HH:mm",
            "dd.MM.yyyy H:mm",
            "dd.MM.yyyy HH:mm",
            "dd.MM.yyyy",
            "dd.MM.yy H:mm",
            "dd.MM.yy HH:mm",
            "dd.MM.yy",
            "MM/dd/yyyy H:mm",
            "MM/dd/yyyy HH:mm",
            "MM/dd/yyyy",
        ]
        for pattern in patterns {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = timeZone
            formatter.dateFormat = pattern
            if let date = formatter.date(from: cleaned) {
                return date
            }
        }
        return BackupCodec.parseISO8601(cleaned)
    }

    private static func computeMergeCandidates(
        exercises: [Exercise],
        variants: [Variant]
    ) -> [VariantMergeCandidate] {
        var candidates: [VariantMergeCandidate] = []
        for exercise in exercises {
            let matching = variants.filter { $0.exerciseId == exercise.id }
            guard matching.count >= 2 else { continue }
            let primary = matching[0]
            for secondary in matching.dropFirst() {
                candidates.append(
                    VariantMergeCandidate(
                        exerciseName: exercise.name,
                        primaryVariantId: primary.id,
                        primaryEquipment: primary.equipment,
                        secondaryVariantId: secondary.id,
                        secondaryEquipment: secondary.equipment
                    )
                )
            }
        }
        return candidates
    }

    private static func resolveMergeTarget(_ id: UUID, merges: [UUID: UUID]) -> UUID {
        var current = id
        var visited = Set<UUID>()
        while let next = merges[current], !visited.contains(current) {
            visited.insert(current)
            current = next
        }
        return current
    }
}
