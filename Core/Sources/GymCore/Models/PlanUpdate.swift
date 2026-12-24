import Foundation

/// One exercise of a finished workout, in the order and grouping the user left it.
public struct WorkoutLayoutEntry: Sendable, Equatable {
    /// Position in `TrainingDay.workoutExercises` this entry comes from; nil for an exercise added during the workout.
    public var planIndex: Int?
    public var exerciseId: UUID
    /// Working sets including those that were left open.
    public var workingSets: Int
    public var hasLoggedWorkingSet: Bool
    public var repRange: RepRange
    public var restSeconds: Int?
    public var supersetGroup: Int?

    public init(
        planIndex: Int?,
        exerciseId: UUID,
        workingSets: Int,
        hasLoggedWorkingSet: Bool,
        repRange: RepRange,
        restSeconds: Int?,
        supersetGroup: Int? = nil
    ) {
        self.planIndex = planIndex
        self.exerciseId = exerciseId
        self.workingSets = workingSets
        self.hasLoggedWorkingSet = hasLoggedWorkingSet
        self.repRange = repRange
        self.restSeconds = restSeconds
        self.supersetGroup = supersetGroup
    }
}

/// One difference between a workout and its plan day. The user can take it over on its own.
public struct PlanChange: Sendable, Equatable, Identifiable {
    public enum Kind: Sendable, Equatable {
        case substituted(oldExerciseId: UUID, newExerciseId: UUID)
        case workingSets(exerciseId: UUID, old: Int, new: Int)
        case added(PlanExercise)
        case removed(exerciseId: UUID)
        /// New order of the exercises that stay in the plan.
        case order(exerciseIds: [UUID])
        /// All supersets of the workout; empty when none is left.
        case supersets([[UUID]])
    }

    public let id: Int
    public let kind: Kind
    let slot: Int?
}

extension TrainingDay {
    /// The exercises in the order a workout starts with: linked exercises are neighbors.
    public var workoutExercises: [PlanExercise] {
        var result = exercises
        result.gatherSupersets()
        result.unlinkSeparatedExercises()
        return result
    }
}

/// Structural differences between a finished workout and the plan day it was started from.
public struct PlanUpdate: Sendable, Equatable {
    /// An exercise with a stable identity: its position in the plan day, or a higher number when it was added.
    private struct Slot: Sendable, Equatable {
        var id: Int
        var exercise: PlanExercise
    }

    private typealias Entry = (offset: Int, element: WorkoutLayoutEntry)

    public let planId: UUID
    /// The day as it is in the plan now.
    public let day: TrainingDay
    public let changes: [PlanChange]
    private let workout: [Slot]

    /// Compares a workout with its plan day. Nil for free workouts, without structural differences, and when the
    /// day was changed or deleted since the workout started.
    public static func detect(
        planVersionId: UUID?,
        trainingDayId: UUID?,
        workout: [WorkoutLayoutEntry],
        plans: [Plan]
    ) -> PlanUpdate? {
        guard let plan = plans.first(where: { $0.versions.contains { $0.id == planVersionId } }),
            let source = plan.versions.first(where: { $0.id == planVersionId })?.days.first(where: {
                $0.id == trainingDayId
            }),
            let day = plan.latestVersion?.days.first(where: { $0.id == trainingDayId }),
            day.exercises == source.exercises
        else { return nil }

        let planned = day.workoutExercises
        guard workout.contains(where: \.hasLoggedWorkingSet),
            workout.compactMap(\.planIndex).allSatisfy(planned.indices.contains)
        else { return nil }
        let slots = slots(planned: planned, workout: workout)
        let changes = changes(planned: planned, slots: slots)
        return changes.isEmpty
            ? nil : PlanUpdate(planId: plan.id, day: day, changes: changes, workout: slots)
    }

    // MARK: - Applying

    /// The plan day with only the changes in `selectedIds`.
    public func updatedDay(selectedIds: Set<Int>) -> TrainingDay {
        var substituted: Set<Int> = []
        var resized: Set<Int> = []
        var added: Set<Int> = []
        var removed: Set<Int> = []
        var takesOrder = false
        var takesSupersets = false
        for change in changes where selectedIds.contains(change.id) {
            switch change.kind {
            case .substituted: substituted.formUnion([change.slot].compactMap { $0 })
            case .workingSets: resized.formUnion([change.slot].compactMap { $0 })
            case .added: added.formUnion([change.slot].compactMap { $0 })
            case .removed: removed.formUnion([change.slot].compactMap { $0 })
            case .order: takesOrder = true
            case .supersets: takesSupersets = true
            }
        }

        let plan = day.workoutExercises
        let workoutOrder = workout.map(\.id)
        let kept = workoutOrder.filter(plan.indices.contains)
        var order = takesOrder ? kept : kept.sorted()
        Self.insert(workoutOrder.filter(added.contains), into: &order, reference: workoutOrder)
        Self.insert(
            plan.indices.filter { !kept.contains($0) && !removed.contains($0) },
            into: &order,
            reference: Array(plan.indices)
        )

        let trained = Dictionary(uniqueKeysWithValues: workout.map { ($0.id, $0.exercise) })
        var exercises = order.compactMap { slot -> PlanExercise? in
            let old = plan.indices.contains(slot) ? plan[slot] : nil
            let new = trained[slot]
            guard var exercise = old ?? new else { return nil }
            if let new, substituted.contains(slot) { exercise.exerciseId = new.exerciseId }
            if let new, resized.contains(slot) { exercise.sets = new.sets }
            exercise.supersetGroup = takesSupersets ? new?.supersetGroup : old?.supersetGroup
            return exercise
        }
        exercises.gatherSupersets()
        exercises.unlinkSeparatedExercises()
        var result = day
        result.exercises = exercises
        return result
    }

    /// False when the selected changes only make sense together with others, for example a superset with a declined
    /// exercise.
    public func changesDay(selectedIds: Set<Int>) -> Bool {
        updatedDay(selectedIds: selectedIds).exercises != day.workoutExercises
    }

    /// Whether `plan` still has the day the changes were detected for.
    public func isOpen(in plan: Plan) -> Bool {
        plan.latestVersion?.days.contains(day) ?? false
    }

    /// A new version of `plan` with the changes in `selectedIds`; nil without a change or when the day was edited
    /// meanwhile.
    public func newVersion(of plan: Plan, selectedIds: Set<Int>, createdAt: Date, reason: String)
        -> PlanVersion?
    {
        guard let days = plan.latestVersion?.days, isOpen(in: plan),
            changesDay(selectedIds: selectedIds)
        else { return nil }
        return PlanVersion(
            createdAt: createdAt,
            reason: reason,
            days: days.map { $0.id == day.id ? updatedDay(selectedIds: selectedIds) : $0 }
        )
    }

    /// Inserts each slot behind the closest one that precedes it in `reference`, or at the front.
    private static func insert(_ slots: [Int], into order: inout [Int], reference: [Int]) {
        for slot in slots {
            let before = reference.prefix { $0 != slot }.last(where: order.contains)
            let index = before.flatMap(order.firstIndex).map { $0 + 1 } ?? 0
            order.insert(slot, at: index)
        }
    }

    // MARK: - Detecting

    /// One slot per exercise. An exercise that was not trained is no wish to change the plan: a planned one stays
    /// as planned, an added one is left out.
    private static func slots(planned: [PlanExercise], workout: [WorkoutLayoutEntry]) -> [Slot] {
        var parts: [(position: Int, planIndex: Int?, exercise: PlanExercise)] = []
        var fromPlan: [Int: [Entry]] = [:]
        for entry in workout.enumerated() {
            if let index = entry.element.planIndex {
                fromPlan[index, default: []].append(entry)
            } else if entry.element.hasLoggedWorkingSet {
                parts.append((entry.offset, nil, planExercise(entry.element)))
            }
        }
        for (index, entries) in fromPlan {
            parts += partsOfPlanned(index, planned[index], entries: entries)
        }
        parts.sort { $0.position < $1.position }

        var exercises = parts.map(\.exercise)
        exercises.unlinkSeparatedExercises()
        var nextId = planned.count
        return zip(parts, exercises).map { part, exercise in
            if let index = part.planIndex { return Slot(id: index, exercise: exercise) }
            defer { nextId += 1 }
            return Slot(id: nextId, exercise: exercise)
        }
    }

    /// Switching the variant or substituting splits a planned exercise once sets are logged, so its entries belong
    /// together. Returns the planned exercise, or its substitute, and other exercises trained in its place,
    /// each with its position in the workout.
    private static func partsOfPlanned(
        _ index: Int,
        _ plan: PlanExercise,
        entries: [Entry]
    ) -> [(position: Int, planIndex: Int?, exercise: PlanExercise)] {
        var trainedIds: [UUID] = []
        for entry in entries
        where entry.element.hasLoggedWorkingSet && !trainedIds.contains(entry.element.exerciseId) {
            trainedIds.append(entry.element.exerciseId)
        }
        guard let owner = trainedIds.first(where: { $0 == plan.exerciseId }) ?? trainedIds.first
        else {
            var exercise = plan
            exercise.supersetGroup = group(of: entries)
            return [(entries[0].offset, index, exercise)]
        }
        return trainedIds.map { exerciseId in
            let own = entries.filter { $0.element.exerciseId == exerciseId }
            let isOwner = exerciseId == owner
            // Sets left open after a switch still count, also when a substitute took them over, but only up to the plan.
            let counted =
                isOwner
                ? entries.filter {
                    $0.element.exerciseId == exerciseId
                        || !trainedIds.contains($0.element.exerciseId)
                }
                : own
            let trainedSets = workingSets(of: own.filter(\.element.hasLoggedWorkingSet))
            var exercise = isOwner ? plan : planExercise(own[0].element)
            exercise.exerciseId = exerciseId
            exercise.sets =
                isOwner
                ? max(trainedSets, min(workingSets(of: counted), plan.sets)) : workingSets(of: own)
            exercise.supersetGroup = group(of: counted)
            return (own[0].offset, isOwner ? index : nil, exercise)
        }
    }

    private static func workingSets(of entries: [Entry]) -> Int {
        entries.reduce(0) { $0 + $1.element.workingSets }
    }

    /// The logged part leaves the superset when an exercise is split, the part that continues stays in it.
    private static func group(of entries: [Entry]) -> Int? {
        entries.compactMap(\.element.supersetGroup).last
    }

    private static func planExercise(_ entry: WorkoutLayoutEntry) -> PlanExercise {
        PlanExercise(
            exerciseId: entry.exerciseId,
            sets: entry.workingSets,
            repRange: entry.repRange,
            restSeconds: entry.restSeconds,
            supersetGroup: entry.supersetGroup
        )
    }

    private static func changes(planned: [PlanExercise], slots: [Slot]) -> [PlanChange] {
        var result: [PlanChange] = []
        func add(_ kind: PlanChange.Kind, slot: Int? = nil) {
            result.append(PlanChange(id: result.count, kind: kind, slot: slot))
        }
        for slot in slots {
            let new = slot.exercise
            guard planned.indices.contains(slot.id) else {
                add(.added(new), slot: slot.id)
                continue
            }
            let old = planned[slot.id]
            if old.exerciseId != new.exerciseId {
                add(
                    .substituted(oldExerciseId: old.exerciseId, newExerciseId: new.exerciseId),
                    slot: slot.id
                )
            }
            if old.sets != new.sets {
                add(
                    .workingSets(exerciseId: new.exerciseId, old: old.sets, new: new.sets),
                    slot: slot.id
                )
            }
        }
        let kept = slots.filter { planned.indices.contains($0.id) }
        for index in planned.indices where !kept.contains(where: { $0.id == index }) {
            add(.removed(exerciseId: planned[index].exerciseId), slot: index)
        }
        if kept.map(\.id) != kept.map(\.id).sorted() {
            add(.order(exerciseIds: kept.map(\.exercise.exerciseId)))
        }
        let plannedGroups = supersets(kept.map { Slot(id: $0.id, exercise: planned[$0.id]) })
        let workoutGroups = supersets(slots)
        if Set(plannedGroups.map { Set($0.map(\.id)) })
            != Set(workoutGroups.map { Set($0.map(\.id)) })
        {
            add(.supersets(workoutGroups.map { $0.map(\.exercise.exerciseId) }))
        }
        return result
    }

    /// Supersets with at least two exercises, in the order of their first one.
    private static func supersets(_ slots: [Slot]) -> [[Slot]] {
        var groups: [Int] = []
        for case let group? in slots.map(\.exercise.supersetGroup) where !groups.contains(group) {
            groups.append(group)
        }
        return groups.map { group in slots.filter { $0.exercise.supersetGroup == group } }.filter {
            $0.count >= 2
        }
    }
}
