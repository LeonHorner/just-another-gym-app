import Foundation

/// A single exercise entry inside an AI-proposed training day.
public struct AIPlanProposalExercise: Codable, Sendable, Equatable {
    public var exerciseName: String
    public var sets: Int
    public var repMin: Int
    public var repMax: Int
    public var restSeconds: Int?
    public var supersetGroup: Int?
    public var note: String?
    public var reason: String

    public init(
        exerciseName: String,
        sets: Int,
        repMin: Int,
        repMax: Int,
        restSeconds: Int? = nil,
        supersetGroup: Int? = nil,
        note: String? = nil,
        reason: String
    ) {
        self.exerciseName = exerciseName
        self.sets = sets
        self.repMin = repMin
        self.repMax = repMax
        self.restSeconds = restSeconds
        self.supersetGroup = supersetGroup
        self.note = note
        self.reason = reason
    }
}

/// A named training day inside an AI-proposed training plan.
public struct AIPlanProposalDay: Codable, Sendable, Equatable {
    public var name: String
    public var exercises: [AIPlanProposalExercise]

    public init(name: String, exercises: [AIPlanProposalExercise]) {
        self.name = name
        self.exercises = exercises
    }
}

/// Versioned proposal payload matching `spec/ai-plan-proposal.schema.json`.
public struct AIPlanProposal: Codable, Sendable, Equatable {
    public static let currentFormatVersion = 1

    public var formatVersion: Int
    public var summary: String
    public var days: [AIPlanProposalDay]

    public init(
        formatVersion: Int = Self.currentFormatVersion,
        summary: String,
        days: [AIPlanProposalDay]
    ) {
        self.formatVersion = formatVersion
        self.summary = summary
        self.days = days
    }
}

/// Structured validation errors raised when a pasted AI plan proposal cannot be accepted.
public enum AIPlanProposalError: Error, Equatable, Sendable, LocalizedError {
    case invalidJSON(String)
    case missingFormatVersion
    case unsupportedFormatVersion(Int)
    case emptySummary
    case emptyDays
    case emptyDayName(dayIndex: Int)
    case emptyExerciseName(dayName: String, exerciseIndex: Int)
    case invalidSetCount(dayName: String, exerciseName: String, sets: Int)
    case invalidRepRange(dayName: String, exerciseName: String, repMin: Int, repMax: Int)
    case invalidRestSeconds(dayName: String, exerciseName: String, restSeconds: Int)
    case invalidSupersetGroup(dayName: String, exerciseName: String, group: Int)
    case missingReason(dayName: String, exerciseName: String)

    public var errorDescription: String? {
        switch self {
        case .invalidJSON(let detail):
            return "Invalid JSON: \(detail)"
        case .missingFormatVersion:
            return "Missing required field 'formatVersion'."
        case .unsupportedFormatVersion(let version):
            return
                "Unsupported proposal formatVersion \(version). Expected \(AIPlanProposal.currentFormatVersion)."
        case .emptySummary:
            return "Proposal summary must not be empty."
        case .emptyDays:
            return "Proposal must contain at least one training day."
        case .emptyDayName(let index):
            return "Day \(index + 1) must have a non-empty name."
        case .emptyExerciseName(let dayName, let index):
            return "Exercise \(index + 1) in '\(dayName)' must have a non-empty name."
        case .invalidSetCount(let dayName, let name, let sets):
            return "'\(name)' in '\(dayName)' has invalid set count (\(sets)). Must be at least 1."
        case .invalidRepRange(let dayName, let name, let repMin, let repMax):
            return "'\(name)' in '\(dayName)' has invalid rep range (\(repMin)-\(repMax))."
        case .invalidRestSeconds(let dayName, let name, let restSeconds):
            return "'\(name)' in '\(dayName)' has invalid rest duration (\(restSeconds) s)."
        case .invalidSupersetGroup(let dayName, let name, let group):
            return
                "'\(name)' in '\(dayName)' has invalid superset group (\(group)). Must be at least 1."
        case .missingReason(let dayName, let name):
            return "'\(name)' in '\(dayName)' must include a non-empty reason."
        }
    }
}

/// Kind of change reported for an exercise inside an AI plan diff.
public enum AIPlanChangeKind: String, Sendable, Equatable {
    case added
    case removed
    case modified
    case reordered
    case unchanged
}

/// Diff entry describing how a single exercise changes between the current plan and a proposal.
public struct AIPlanExerciseChange: Sendable, Equatable, Identifiable {
    public var id: String {
        "\(dayName)::\(exerciseName)::\(kind.rawValue)::\(newIndex ?? -1)::\(oldIndex ?? -1)"
    }
    public var dayName: String
    public var exerciseName: String
    public var kind: AIPlanChangeKind
    public var oldIndex: Int?
    public var newIndex: Int?
    public var oldSummary: String?
    public var newSummary: String?
    public var reason: String?

    public init(
        dayName: String,
        exerciseName: String,
        kind: AIPlanChangeKind,
        oldIndex: Int? = nil,
        newIndex: Int? = nil,
        oldSummary: String? = nil,
        newSummary: String? = nil,
        reason: String? = nil
    ) {
        self.dayName = dayName
        self.exerciseName = exerciseName
        self.kind = kind
        self.oldIndex = oldIndex
        self.newIndex = newIndex
        self.oldSummary = oldSummary
        self.newSummary = newSummary
        self.reason = reason
    }
}

/// Diff result for a single training day.
public struct AIPlanDayDiff: Sendable, Equatable, Identifiable {
    /// Position in the diff. The name does not identify a day, because several days can share it.
    public var id: Int
    public var name: String
    public var isNewDay: Bool
    public var isRemovedDay: Bool
    public var changes: [AIPlanExerciseChange]

    public init(
        id: Int = 0,
        name: String,
        isNewDay: Bool = false,
        isRemovedDay: Bool = false,
        changes: [AIPlanExerciseChange]
    ) {
        self.id = id
        self.name = name
        self.isNewDay = isNewDay
        self.isRemovedDay = isRemovedDay
        self.changes = changes
    }
}

/// Complete structured diff between the active `PlanVersion` and a validated `AIPlanProposal`.
public struct AIPlanDiff: Sendable, Equatable {
    public var summary: String
    public var days: [AIPlanDayDiff]

    public var hasChanges: Bool {
        days.contains { day in
            day.isNewDay || day.isRemovedDay || day.changes.contains { $0.kind != .unchanged }
        }
    }

    public init(summary: String, days: [AIPlanDayDiff]) {
        self.summary = summary
        self.days = days
    }
}

/// Builds a self-contained offline "Export for AI" text containing only training data.
public enum AIExporter {
    private struct HistorySet: Encodable {
        let weight: Double?
        let reps: Int?
        let rir: Int?
    }

    private struct HistorySession: Encodable {
        let date: String
        let sets: [HistorySet]
    }

    private struct VariantHistoryPayload: Encodable {
        let exercise: String
        let equipment: String
        let name: String?
        let weightKind: String
        let gymAvailability: String
        let settings: String
        let sessions: [HistorySession]
    }

    /// Generates the prompt + compact JSON training history covering the last `historyWeeks` (clamped 6...8).
    public static func buildExportText(
        snapshot: GymDataSnapshot,
        activePlan: Plan? = nil,
        now: Date,
        historyWeeks: Int = 8,
        userRequest: String? = nil
    ) -> String {
        let clampedWeeks = min(max(historyWeeks, 6), 8)
        let cutoff = now.addingTimeInterval(-Double(clampedWeeks) * 7.0 * 86_400.0)
        let unit = snapshot.weightUnit
        let planToInclude = activePlan ?? snapshot.plans.first

        let isoDate = ISO8601DateFormatter()
        isoDate.formatOptions = [.withFullDate]

        // Stored data can repeat an id after an import by an earlier version. The first entry
        // counts.
        let exerciseById = Dictionary(
            snapshot.exercises.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let variantById = Dictionary(
            snapshot.variants.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        let recentSessions = snapshot.sessions
            .filter { $0.startedAt >= cutoff && $0.startedAt <= now }
            .sorted { $0.startedAt < $1.startedAt }

        var sessionsByVariant: [UUID: [HistorySession]] = [:]
        for session in recentSessions {
            let dateString = isoDate.string(from: session.startedAt)
            for entry in session.exercises {
                let workingSets = entry.sets
                    .filter { $0.type == .working }
                    .map {
                        HistorySet(
                            weight: $0.weight.map(unit.value(fromKilograms:)),
                            reps: $0.reps,
                            rir: $0.rir
                        )
                    }
                guard !workingSets.isEmpty else { continue }
                sessionsByVariant[entry.variantId, default: []].append(
                    HistorySession(date: dateString, sets: workingSets)
                )
            }
        }

        let historyPayload: [VariantHistoryPayload] = sessionsByVariant.keys
            .compactMap { variantId -> VariantHistoryPayload? in
                guard
                    let variant = variantById[variantId],
                    let exercise = exerciseById[variant.exerciseId],
                    let entries = sessionsByVariant[variantId]
                else {
                    return nil
                }
                return VariantHistoryPayload(
                    exercise: exercise.name,
                    equipment: variant.equipment,
                    name: variant.name,
                    weightKind: variant.weightKind.rawValue,
                    gymAvailability: variant.gymAvailability.rawValue,
                    settings: variant.settings,
                    sessions: entries
                )
            }
            .sorted { lhs, rhs in
                if lhs.exercise != rhs.exercise { return lhs.exercise < rhs.exercise }
                return lhs.equipment < rhs.equipment
            }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let compactHistoryJSON =
            (try? encoder.encode(historyPayload))
            .flatMap { String(data: $0, encoding: .utf8) } ?? "[]"

        var lines: [String] = []
        lines.append("# Training Plan Review Request")
        lines.append("")
        lines.append(
            "Please review my strength training plan and recent history below and respond with a JSON plan proposal matching formatVersion \(AIPlanProposal.currentFormatVersion)."
        )
        lines.append("Return ONLY valid JSON with this structure (no markdown fences needed):")
        lines.append(
            """
            {"formatVersion":1,"summary":"Short rationale","days":[{"name":"Day name","exercises":[{"exerciseName":"Name","sets":3,"repMin":8,"repMax":12,"restSeconds":90,"supersetGroup":null,"note":null,"reason":"Why this exercise is kept, changed, added, or removed"}]}]}
            """
        )
        lines.append(
            "Use \"restSeconds\": null to keep the default rest of the exercise."
        )
        lines.append("")
        lines.append("## Progression Rules")
        lines.append(
            "- Double progression per variant and training day (working sets only; warm-ups excluded)."
        )
        lines.append(
            "- If all working sets reach repMax at the working weight: increase load by one step next session. The target per set is the reps matching the estimated 10RM of the last session, from repMin to repMax."
        )
        lines.append(
            "- If a later set of the last session was heavier (at least repMin reps) with a higher estimated 10RM than the first: start the next session with its weight (default, can be turned off)."
        )
        lines.append("- Otherwise hold weight and add +1 rep per set (capped at repMax).")
        lines.append(
            "- If the first working set falls below repMin: decrease one step next session."
        )
        lines.append(
            "- Three flat sessions at the same load flag stagnation (manual reset decision only): fewer reps at the same load if all sets are close to repMax, otherwise about 90 % of the load."
        )
        lines.append(
            "- After more than 2 weeks without an exercise: repeat the last session. If its primary muscles also rested for more than 3 weeks, a 10 % lighter load is offered (20 % after 6 weeks)."
        )
        lines.append("")
        lines.append("## Weight Unit")
        lines.append(unit.rawValue)
        lines.append("")

        lines.append("## Gyms & Variants")
        if snapshot.gyms.isEmpty {
            lines.append("- No gyms configured.")
        } else {
            for gym in snapshot.gyms {
                lines.append("- Gym: \(gym.name)\(gym.isInactive ? " (no longer used)" : "")")
            }
        }
        for variant in snapshot.variants.sorted(by: { $0.equipment < $1.equipment }) {
            let exName = exerciseById[variant.exerciseId]?.name ?? "Unknown"
            let availability =
                variant.gymAvailability == .allGyms
                ? "all gyms" : "\(variant.gymIds.count) selected gym(s)"
            let baseSuffix =
                variant.baseWeight.map { ", base \(unit.value(fromKilograms: $0))" } ?? ""
            let nameSuffix = variant.name.map { " “\($0)”" } ?? ""
            let settingsSuffix = variant.settings.isEmpty ? "" : " | settings: \(variant.settings)"
            lines.append(
                "- \(exName) — \(variant.equipment)\(nameSuffix) (\(variant.weightKind.rawValue)\(baseSuffix), \(availability))\(settingsSuffix)"
            )
        }
        lines.append("")

        lines.append("## Active Plan")
        if let plan = planToInclude, let version = plan.latestVersion {
            lines.append("Plan: \(plan.name)")
            for day in version.days {
                lines.append("### \(day.name)")
                for (index, ex) in day.exercises.enumerated() {
                    let name = exerciseById[ex.exerciseId]?.name ?? "Unknown"
                    let superset = ex.supersetGroup.map { " [Superset \($0)]" } ?? ""
                    let rest =
                        ex.restSeconds.map { ", rest \($0)s" }
                        ?? ", default rest \(snapshot.exercises.restSeconds(of: ex))s"
                    lines.append(
                        "\(index + 1). \(name): \(ex.sets)×\(ex.repRange.min)-\(ex.repRange.max)\(rest)\(superset)"
                    )
                }
            }
        } else {
            lines.append("No active plan yet.")
        }
        lines.append("")

        lines.append("## Recent History (last \(clampedWeeks) weeks, compact JSON)")
        lines.append(compactHistoryJSON)

        if let request = userRequest?.trimmingCharacters(in: .whitespacesAndNewlines),
            !request.isEmpty
        {
            lines.append("")
            lines.append("## User Request")
            lines.append(request)
        }

        return lines.joined(separator: "\n")
    }
}

/// Strictly validates pasted AI plan proposals, computes structured diffs, and applies them as a new `PlanVersion`.
public enum AIPlanProposalValidator {
    private struct VersionProbe: Decodable {
        let formatVersion: Int?
    }

    /// Parses and validates the entire proposal JSON (all-or-nothing; never partially accepted).
    public static func parseAndValidate(_ rawJSON: String) throws -> AIPlanProposal {
        let trimmed = stripOptionalCodeFence(rawJSON)
        guard let data = trimmed.data(using: .utf8) else {
            throw AIPlanProposalError.invalidJSON("Text is not valid UTF-8.")
        }

        let probe: VersionProbe
        do {
            probe = try JSONDecoder().decode(VersionProbe.self, from: data)
        } catch {
            throw AIPlanProposalError.invalidJSON(error.localizedDescription)
        }

        guard let version = probe.formatVersion else {
            throw AIPlanProposalError.missingFormatVersion
        }
        guard version == AIPlanProposal.currentFormatVersion else {
            throw AIPlanProposalError.unsupportedFormatVersion(version)
        }

        let proposal: AIPlanProposal
        do {
            proposal = try JSONDecoder().decode(AIPlanProposal.self, from: data)
        } catch {
            throw AIPlanProposalError.invalidJSON(error.localizedDescription)
        }

        guard !proposal.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AIPlanProposalError.emptySummary
        }
        guard !proposal.days.isEmpty else {
            throw AIPlanProposalError.emptyDays
        }

        for (dayIndex, day) in proposal.days.enumerated() {
            let dayName = day.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !dayName.isEmpty else {
                throw AIPlanProposalError.emptyDayName(dayIndex: dayIndex)
            }
            for (exIndex, ex) in day.exercises.enumerated() {
                let exName = ex.exerciseName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !exName.isEmpty else {
                    throw AIPlanProposalError.emptyExerciseName(
                        dayName: dayName,
                        exerciseIndex: exIndex
                    )
                }
                guard ex.sets >= 1 else {
                    throw AIPlanProposalError.invalidSetCount(
                        dayName: dayName,
                        exerciseName: exName,
                        sets: ex.sets
                    )
                }
                guard ex.repMin >= 1, ex.repMax >= ex.repMin else {
                    throw AIPlanProposalError.invalidRepRange(
                        dayName: dayName,
                        exerciseName: exName,
                        repMin: ex.repMin,
                        repMax: ex.repMax
                    )
                }
                if let rest = ex.restSeconds, rest < 0 {
                    throw AIPlanProposalError.invalidRestSeconds(
                        dayName: dayName,
                        exerciseName: exName,
                        restSeconds: rest
                    )
                }
                if let group = ex.supersetGroup, group < 1 {
                    throw AIPlanProposalError.invalidSupersetGroup(
                        dayName: dayName,
                        exerciseName: exName,
                        group: group
                    )
                }
                guard !ex.reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw AIPlanProposalError.missingReason(dayName: dayName, exerciseName: exName)
                }
            }
        }

        return proposal
    }

    /// Computes a per-day, per-exercise diff comparing `currentVersion` against `proposal`.
    public static func diff(
        proposal: AIPlanProposal,
        against currentVersion: PlanVersion?,
        exercises: [Exercise]
    ) -> AIPlanDiff {
        let exerciseNameById = Dictionary(
            exercises.map { ($0.id, $0.name) },
            uniquingKeysWith: { first, _ in first }
        )
        let currentDays = currentVersion?.days ?? []
        // Several days can have the same name, so each proposed day is compared with the next one of
        // its name that is still unmatched.
        var unmatchedDayIndices = Dictionary(grouping: currentDays.indices) { index in
            normalize(currentDays[index].name)
        }
        var matchedDayIndices = Set<Int>()
        var dayDiffs: [AIPlanDayDiff] = []

        for proposedDay in proposal.days {
            let dayKey = normalize(proposedDay.name)
            guard let oldDayIndex = unmatchedDayIndices[dayKey]?.first else {
                let addedChanges = proposedDay.exercises.enumerated().map { idx, ex in
                    AIPlanExerciseChange(
                        dayName: proposedDay.name,
                        exerciseName: ex.exerciseName,
                        kind: .added,
                        newIndex: idx,
                        newSummary: summarize(ex),
                        reason: ex.reason
                    )
                }
                dayDiffs.append(
                    AIPlanDayDiff(
                        id: dayDiffs.count,
                        name: proposedDay.name,
                        isNewDay: true,
                        changes: addedChanges
                    )
                )
                continue
            }

            unmatchedDayIndices[dayKey]?.removeFirst()
            matchedDayIndices.insert(oldDayIndex)
            let oldDay = currentDays[oldDayIndex]

            var oldEntries:
                [(
                    index: Int, name: String, summary: String, sets: Int, repMin: Int, repMax: Int,
                    restSeconds: Int?, supersetGroup: Int?, note: String?
                )] = []
            for (idx, ex) in oldDay.exercises.enumerated() {
                let name = exerciseNameById[ex.exerciseId] ?? "Unknown"
                oldEntries.append(
                    (
                        index: idx,
                        name: name,
                        summary: summarize(ex),
                        sets: ex.sets,
                        repMin: ex.repRange.min,
                        repMax: ex.repRange.max,
                        restSeconds: ex.restSeconds,
                        supersetGroup: ex.supersetGroup,
                        note: ex.note
                    )
                )
            }

            let oldByKey = Dictionary(
                oldEntries.map { (normalize($0.name), $0) },
                uniquingKeysWith: { first, _ in first }
            )
            var matchedOldKeys = Set<String>()
            var changes: [AIPlanExerciseChange] = []

            for (newIdx, newEx) in proposedDay.exercises.enumerated() {
                let key = normalize(newEx.exerciseName)
                guard let old = oldByKey[key] else {
                    changes.append(
                        AIPlanExerciseChange(
                            dayName: proposedDay.name,
                            exerciseName: newEx.exerciseName,
                            kind: .added,
                            newIndex: newIdx,
                            newSummary: summarize(newEx),
                            reason: newEx.reason
                        )
                    )
                    continue
                }
                matchedOldKeys.insert(key)
                let parametersChanged =
                    old.sets != newEx.sets
                    || old.repMin != newEx.repMin
                    || old.repMax != newEx.repMax
                    || old.restSeconds != newEx.restSeconds
                    || old.supersetGroup != newEx.supersetGroup
                    || (old.note ?? "") != (newEx.note ?? "")

                let kind: AIPlanChangeKind
                if parametersChanged {
                    kind = .modified
                } else if old.index != newIdx {
                    kind = .reordered
                } else {
                    kind = .unchanged
                }

                changes.append(
                    AIPlanExerciseChange(
                        dayName: proposedDay.name,
                        exerciseName: newEx.exerciseName,
                        kind: kind,
                        oldIndex: old.index,
                        newIndex: newIdx,
                        oldSummary: old.summary,
                        newSummary: summarize(newEx),
                        reason: newEx.reason
                    )
                )
            }

            for old in oldEntries where !matchedOldKeys.contains(normalize(old.name)) {
                changes.append(
                    AIPlanExerciseChange(
                        dayName: proposedDay.name,
                        exerciseName: old.name,
                        kind: .removed,
                        oldIndex: old.index,
                        oldSummary: old.summary
                    )
                )
            }

            dayDiffs.append(
                AIPlanDayDiff(id: dayDiffs.count, name: proposedDay.name, changes: changes)
            )
        }

        for (index, oldDay) in currentDays.enumerated() where !matchedDayIndices.contains(index) {
            let removedChanges = oldDay.exercises.enumerated().map { idx, ex in
                let name = exerciseNameById[ex.exerciseId] ?? "Unknown"
                return AIPlanExerciseChange(
                    dayName: oldDay.name,
                    exerciseName: name,
                    kind: .removed,
                    oldIndex: idx,
                    oldSummary: summarize(ex)
                )
            }
            dayDiffs.append(
                AIPlanDayDiff(
                    id: dayDiffs.count,
                    name: oldDay.name,
                    isRemovedDay: true,
                    changes: removedChanges
                )
            )
        }

        return AIPlanDiff(summary: proposal.summary, days: dayDiffs)
    }

    /// Converts an accepted `AIPlanProposal` into a brand new `PlanVersion` (plus any newly introduced exercises).
    /// A day that matches one of `current` keeps its id, so that the cycle and the history of the day go on.
    /// A proposal cannot state planned warm-up sets, so exercises keep those of `current`.
    public static func apply(
        proposal: AIPlanProposal,
        to current: PlanVersion?,
        existingExercises: [Exercise],
        createdAt: Date
    ) -> (planVersion: PlanVersion, newExercises: [Exercise]) {
        var exerciseByKey: [String: Exercise] = Dictionary(
            existingExercises.map { (normalize($0.name), $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var newExercises: [Exercise] = []

        let days: [TrainingDay] = proposal.days.enumerated().map { dayIndex, day in
            // Days with the same name are matched in their order, as in the diff.
            let dayName = normalize(day.name)
            let sameName = (current?.days ?? []).filter { normalize($0.name) == dayName }
            let dayOccurrence = proposal.days.prefix(dayIndex)
                .filter { normalize($0.name) == dayName }.count
            let currentDay =
                sameName.indices.contains(dayOccurrence) ? sameName[dayOccurrence] : nil
            var planExercises: [PlanExercise] = []
            for ex in day.exercises {
                let key = normalize(ex.exerciseName)
                let exercise: Exercise
                if let existing = exerciseByKey[key] {
                    exercise = existing
                } else {
                    let created = Exercise(
                        name: ex.exerciseName.trimmingCharacters(in: .whitespacesAndNewlines)
                    )
                    exerciseByKey[key] = created
                    newExercises.append(created)
                    exercise = created
                }

                planExercises.append(
                    PlanExercise(
                        exerciseId: exercise.id,
                        sets: ex.sets,
                        repRange: RepRange(min: ex.repMin, max: ex.repMax),
                        restSeconds: ex.restSeconds,
                        supersetGroup: ex.supersetGroup,
                        note: ex.note,
                        warmUpSets: plannedWarmUpSets(
                            of: exercise.id,
                            occurrence: planExercises.filter { $0.exerciseId == exercise.id }.count,
                            days: [currentDay].compactMap { $0 } + (current?.days ?? [])
                        )
                    )
                )
            }
            return TrainingDay(
                id: currentDay?.id ?? UUID(),
                name: day.name.trimmingCharacters(in: .whitespacesAndNewlines),
                exercises: planExercises
            )
        }

        let version = PlanVersion(
            createdAt: createdAt,
            reason: proposal.summary.trimmingCharacters(in: .whitespacesAndNewlines),
            days: days
        )
        return (version, newExercises)
    }

    /// Takes the number from the first of `days` with the exercise. That is the day itself or, because a proposal can
    /// rename days and move exercises, another one. `occurrence` counts earlier entries on the proposed day.
    private static func plannedWarmUpSets(
        of exerciseId: UUID,
        occurrence: Int,
        days: [TrainingDay]
    ) -> Int {
        let planned =
            days.map { day in day.exercises.filter { $0.exerciseId == exerciseId } }
            .first { !$0.isEmpty } ?? []
        return planned.indices.contains(occurrence) ? planned[occurrence].warmUpSets : 0
    }

    private static func normalize(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func summarize(_ ex: PlanExercise) -> String {
        var parts = ["\(ex.sets)×\(ex.repRange.min)–\(ex.repRange.max)"]
        if let rest = ex.restSeconds { parts.append("\(rest)s rest") }
        if let group = ex.supersetGroup { parts.append("Superset \(group)") }
        return parts.joined(separator: " · ")
    }

    private static func summarize(_ ex: AIPlanProposalExercise) -> String {
        var parts = ["\(ex.sets)×\(ex.repMin)–\(ex.repMax)"]
        if let rest = ex.restSeconds { parts.append("\(rest)s rest") }
        if let group = ex.supersetGroup { parts.append("Superset \(group)") }
        return parts.joined(separator: " · ")
    }

    private static func stripOptionalCodeFence(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("```") else { return trimmed }
        var lines = trimmed.components(separatedBy: "\n")
        if !lines.isEmpty, lines[0].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
            lines.removeFirst()
        }
        if let last = lines.last, last.trimmingCharacters(in: .whitespaces) == "```" {
            lines.removeLast()
        }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
