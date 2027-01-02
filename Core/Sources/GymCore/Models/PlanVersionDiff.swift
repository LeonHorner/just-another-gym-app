import Foundation

/// One changed setting of an exercise that is in both versions.
public enum PlanFieldChange: Sendable, Equatable {
    case workingSets(old: Int, new: Int)
    case warmUpSets(old: Int, new: Int)
    case repRange(old: RepRange, new: RepRange)
    /// Nil when the plan sets no rest.
    case rest(old: Int?, new: Int?)
    /// Nil when there is no note.
    case note(old: String?, new: String?)
}

/// Position in the old and in the new version, counted from 1.
public struct PlanMove: Sendable, Equatable {
    public let old: Int
    public let new: Int

    public init(old: Int, new: Int) {
        self.old = old
        self.new = new
    }
}

/// One changed exercise of a training day.
public enum PlanExerciseDiff: Sendable, Equatable {
    case added(PlanExercise)
    case removed(PlanExercise)
    /// `replacedExerciseId` is set when another exercise took its place. `move` is nil when the order stayed.
    case changed(
        exerciseId: UUID,
        replacedExerciseId: UUID?,
        fields: [PlanFieldChange],
        move: PlanMove?
    )
}

/// One changed training day.
public enum PlanDayDiff: Sendable, Equatable {
    case added(TrainingDay)
    case removed(TrainingDay)
    case changed(PlanDayChanges)
}

/// What changed in a training day that is in both versions.
public struct PlanDayChanges: Sendable, Equatable {
    public let name: String
    /// Set when the day was renamed.
    public let oldName: String?
    /// Nil when the order of the days stayed.
    public let move: PlanMove?
    /// Added and changed exercises in their new order, then the removed ones.
    public let exercises: [PlanExerciseDiff]
    /// All supersets of the new version, empty when none is left; nil when they stayed the same.
    public let supersets: [[UUID]]?

    public init(
        name: String,
        oldName: String? = nil,
        move: PlanMove? = nil,
        exercises: [PlanExerciseDiff] = [],
        supersets: [[UUID]]? = nil
    ) {
        self.name = name
        self.oldName = oldName
        self.move = move
        self.exercises = exercises
        self.supersets = supersets
    }
}

/// A version of a plan with its differences to the version before it.
public struct PlanHistoryEntry: Sendable, Equatable, Identifiable {
    /// Counted from 1 for the initial version.
    public let number: Int
    public let version: PlanVersion
    /// Nil for the initial version, empty when days and exercises stayed the same.
    public let changes: [PlanDayDiff]?

    public var id: UUID { version.id }
}

extension Plan {
    /// All versions, the newest first.
    public var history: [PlanHistoryEntry] {
        let ordered = versions.enumerated().sorted {
            ($0.element.createdAt, $0.offset) < ($1.element.createdAt, $1.offset)
        }.map(\.element)
        return ordered.indices.reversed().map { index in
            PlanHistoryEntry(
                number: index + 1,
                version: ordered[index],
                changes: index == 0 ? nil : ordered[index].changes(since: ordered[index - 1])
            )
        }
    }
}

extension PlanVersion {
    /// Added and changed days in their new order, then the removed ones. Unchanged days are left out.
    public func changes(since old: PlanVersion) -> [PlanDayDiff] {
        let pairs = Self.matchDays(old.days, days)
        let moves = PlanMove.moves(pairs)
        var result: [PlanDayDiff] = []
        for (index, day) in days.enumerated() {
            guard let oldIndex = pairs[index] else {
                result.append(.added(day))
                continue
            }
            if let changes = day.changes(since: old.days[oldIndex], move: moves[index]) {
                result.append(.changed(changes))
            }
        }
        let kept = Set(pairs.values)
        return result
            + old.days.indices.filter { !kept.contains($0) }.map { .removed(old.days[$0]) }
    }

    /// Old index for each new index. Days keep their id when a plan is changed. Applied AI proposals used to
    /// have new ids, so the remaining days are matched by their name in order.
    private static func matchDays(_ old: [TrainingDay], _ new: [TrainingDay]) -> [Int: Int] {
        var pairs: [Int: Int] = [:]
        var open = Array(old.indices)
        func match(_ isSame: (TrainingDay, TrainingDay) -> Bool) {
            for index in new.indices where pairs[index] == nil {
                guard let position = open.firstIndex(where: { isSame(old[$0], new[index]) }) else {
                    continue
                }
                pairs[index] = open.remove(at: position)
            }
        }
        match { $0.id == $1.id }
        match { $0.name.trimmed.lowercased() == $1.name.trimmed.lowercased() }
        return pairs
    }
}

extension TrainingDay {
    /// Nil when nothing changed.
    fileprivate func changes(since old: TrainingDay, move: PlanMove?) -> PlanDayChanges? {
        let pairs = Self.matchExercises(old.exercises, exercises)
        let moves = PlanMove.moves(pairs)
        var diffs: [PlanExerciseDiff] = []
        for (index, exercise) in exercises.enumerated() {
            guard let oldIndex = pairs[index] else {
                diffs.append(.added(exercise))
                continue
            }
            let previous = old.exercises[oldIndex]
            let isReplaced = previous.exerciseId != exercise.exerciseId
            let fields = exercise.fieldChanges(since: previous)
            if isReplaced || !fields.isEmpty || moves[index] != nil {
                diffs.append(
                    .changed(
                        exerciseId: exercise.exerciseId,
                        replacedExerciseId: isReplaced ? previous.exerciseId : nil,
                        fields: fields,
                        move: moves[index]
                    )
                )
            }
        }
        let kept = Set(pairs.values)
        diffs += old.exercises.indices.filter { !kept.contains($0) }.map {
            .removed(old.exercises[$0])
        }

        let isRenamed = old.name.trimmed != name.trimmed
        let supersets = supersetChange(since: old, pairs: pairs)
        guard isRenamed || move != nil || !diffs.isEmpty || supersets != nil else { return nil }
        return PlanDayChanges(
            name: name,
            oldName: isRenamed ? old.name : nil,
            move: move,
            exercises: diffs,
            supersets: supersets
        )
    }

    /// Old index for each new index. An exercise that is on the day more than once is matched in order. A removed and
    /// an added exercise at the same place are a replacement, if there is only one of each.
    private static func matchExercises(_ old: [PlanExercise], _ new: [PlanExercise]) -> [Int: Int] {
        var pairs: [Int: Int] = [:]
        var open = Array(old.indices)
        for (index, exercise) in new.enumerated() {
            if let position = open.firstIndex(where: {
                old[$0].exerciseId == exercise.exerciseId
            }) {
                pairs[index] = open.remove(at: position)
            }
        }

        // The place of an unmatched exercise is the old index of the closest matched one above it, or -1.
        let kept = Set(pairs.values)
        var place = -1
        var removed: [Int: [Int]] = [:]
        for index in old.indices {
            if kept.contains(index) {
                place = index
            } else {
                removed[place, default: []].append(index)
            }
        }
        place = -1
        var added: [Int: [Int]] = [:]
        for index in new.indices {
            if let oldIndex = pairs[index] {
                place = oldIndex
            } else {
                added[place, default: []].append(index)
            }
        }
        for (place, indices) in added {
            guard indices.count == 1, let candidates = removed[place], candidates.count == 1 else {
                continue
            }
            pairs[indices[0]] = candidates[0]
        }
        return pairs
    }

    /// Supersets of this version if their members differ, not counting exercises that were removed.
    private func supersetChange(since old: TrainingDay, pairs: [Int: Int]) -> [[UUID]]? {
        let newIndices = Dictionary(uniqueKeysWithValues: pairs.map { ($0.value, $0.key) })
        let oldGroups = Self.supersets(
            old.exercises.indices.compactMap { index in
                newIndices[index].map { ($0, old.exercises[index].supersetGroup) }
            }
        )
        let newGroups = Self.supersets(exercises.indices.map { ($0, exercises[$0].supersetGroup) })
        guard Set(oldGroups.map(Set.init)) != Set(newGroups.map(Set.init)) else { return nil }
        return newGroups.map { $0.map { exercises[$0].exerciseId } }
    }

    /// Groups with at least two exercises, in the order of their first one.
    private static func supersets(_ members: [(index: Int, group: Int?)]) -> [[Int]] {
        Dictionary(grouping: members.filter { $0.group != nil }, by: \.group).values
            .filter { $0.count >= 2 }
            .map { $0.map(\.index) }
            .sorted { $0[0] < $1[0] }
    }
}

extension PlanExercise {
    fileprivate func fieldChanges(since old: PlanExercise) -> [PlanFieldChange] {
        var changes: [PlanFieldChange] = []
        if old.warmUpSets != warmUpSets {
            changes.append(.warmUpSets(old: old.warmUpSets, new: warmUpSets))
        }
        if old.sets != sets { changes.append(.workingSets(old: old.sets, new: sets)) }
        if old.repRange != repRange { changes.append(.repRange(old: old.repRange, new: repRange)) }
        if old.restSeconds != restSeconds {
            changes.append(.rest(old: old.restSeconds, new: restSeconds))
        }
        if old.visibleNote != visibleNote {
            changes.append(.note(old: old.visibleNote, new: visibleNote))
        }
        return changes
    }

    private var visibleNote: String? {
        guard let text = note?.trimmed, !text.isEmpty else { return nil }
        return text
    }
}

extension PlanMove {
    /// The fewest moves that explain the new order, by new index. Neighbors that only gave way did not move.
    /// `pairs` maps new to old indices.
    fileprivate static func moves(_ pairs: [Int: Int]) -> [Int: PlanMove] {
        let items = pairs.map { (new: $0.key, old: $0.value) }.sorted { $0.new < $1.new }
        // Longest run in the old order. Among equally long ones, those that keep more positions win.
        var weights: [Int] = []
        var previous: [Int?] = []
        for (index, item) in items.enumerated() {
            var best: Int?
            for candidate in 0..<index
            where items[candidate].old < item.old
                && weights[candidate] > best.map({ weights[$0] }) ?? 0
            {
                best = candidate
            }
            let own = items.count + 1 + (item.old == item.new ? 1 : 0)
            weights.append(own + (best.map { weights[$0] } ?? 0))
            previous.append(best)
        }
        var staying = Set<Int>()
        var next = weights.firstIndex { $0 == weights.max() }
        while let index = next {
            staying.insert(index)
            next = previous[index]
        }
        var result: [Int: PlanMove] = [:]
        for (index, item) in items.enumerated() where !staying.contains(index) {
            result[item.new] = PlanMove(old: item.old + 1, new: item.new + 1)
        }
        return result
    }
}

extension String {
    fileprivate var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
