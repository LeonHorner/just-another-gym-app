import Foundation
import GymCore
import Observation

/// Values of an open set before an earlier set with too few reps lowered them.
struct WeightBeforeReduction: Codable, Equatable, Sendable {
    let weight: Double?
    let suggestedWeight: Double?
    /// Missing in drafts of older app versions, like `suggestedReps`.
    var reps: Int?
    var suggestedReps: Int?
}

/// One editable set row inside an active workout exercise.
struct ActiveSetRow: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var type: SetType
    var weight: Double?
    var reps: Int?
    var rir: Int?
    var suggestedWeight: Double?
    var suggestedReps: Int?
    /// Weight carried over from the previous logged set because no suggestion exists (first time with this variant).
    var prefilledWeight: Double?
    /// Set while the weight is lowered by an earlier set, so that correcting that set brings it back.
    var beforeReduction: WeightBeforeReduction?
    var isCompleted: Bool
    /// True for a warm-up set of the plan, which follows a changed variant or exercise. Missing in drafts of older app
    /// versions.
    var isPlannedWarmUp: Bool?

    init(
        id: UUID = UUID(),
        type: SetType,
        weight: Double? = nil,
        reps: Int? = nil,
        rir: Int? = nil,
        suggestedWeight: Double? = nil,
        suggestedReps: Int? = nil,
        prefilledWeight: Double? = nil,
        beforeReduction: WeightBeforeReduction? = nil,
        isCompleted: Bool = false,
        isPlannedWarmUp: Bool? = nil
    ) {
        self.id = id
        self.type = type
        self.weight = weight
        self.reps = reps
        self.rir = rir
        self.suggestedWeight = suggestedWeight
        self.suggestedReps = suggestedReps
        self.prefilledWeight = prefilledWeight
        self.beforeReduction = beforeReduction
        self.isCompleted = isCompleted
        self.isPlannedWarmUp = isPlannedWarmUp
    }

    private var hasOwnWeight: Bool {
        weight != nil && weight != suggestedWeight && weight != prefilledWeight
    }

    private var hasOwnReps: Bool { reps != nil && reps != suggestedReps }

    /// Takes over a lowered `target` and remembers the planned values. Values the user entered stay. They are not
    /// remembered, because an entry of the lowered value later replaces them.
    fileprivate mutating func reduce(to target: SetTarget) {
        beforeReduction = WeightBeforeReduction(
            weight: hasOwnWeight ? suggestedWeight : weight,
            suggestedWeight: suggestedWeight,
            reps: hasOwnReps ? suggestedReps : reps,
            suggestedReps: suggestedReps
        )
        if !hasOwnWeight { weight = target.weight }
        if !hasOwnReps { reps = target.reps }
        suggestedWeight = target.weight
        suggestedReps = target.reps
    }

    /// Brings back the values from before the reduction, except for values the user entered.
    fileprivate mutating func undoReduction() {
        guard let former = beforeReduction else { return }
        if !hasOwnWeight { weight = former.weight }
        suggestedWeight = former.suggestedWeight
        if let formerReps = former.suggestedReps {
            if !hasOwnReps { reps = former.reps }
            suggestedReps = formerReps
        }
        beforeReduction = nil
    }
}

/// One exercise block inside an active workout session (plan-based or free).
struct ActiveExerciseItem: Identifiable, Codable, Equatable, Sendable, SupersetMember {
    let id: UUID
    var exerciseId: UUID
    var variantId: UUID?
    var repRange: RepRange
    var plannedSets: Int
    var restSeconds: Int
    /// The rest of the plan, or the one set during this workout. Nil if `restSeconds` came from the exercise, and in
    /// drafts of older app versions.
    var restOverride: Int?
    var supersetGroup: Int?
    var note: String?
    var isSkipped: Bool
    var isPlanned: Bool
    /// Position in the plan day as the workout started; nil for added exercises and drafts of older app versions.
    var planIndex: Int?
    var rationale: ProgressionRationale
    var reductionWeight: Double?
    var stagnationResetWeight: Double?
    /// Repetitions per working set for a reset at the same weight, instead of `stagnationResetWeight`.
    var stagnationResetReps: [Int]?
    var stagnationHandled: Bool
    var sets: [ActiveSetRow]
    var previousSets: [WorkoutSet]

    init(
        id: UUID = UUID(),
        exerciseId: UUID,
        variantId: UUID?,
        repRange: RepRange,
        plannedSets: Int,
        restSeconds: Int,
        supersetGroup: Int? = nil,
        note: String? = nil,
        isSkipped: Bool = false,
        isPlanned: Bool = true,
        planIndex: Int? = nil,
        rationale: ProgressionRationale = .noHistory,
        reductionWeight: Double? = nil,
        stagnationResetWeight: Double? = nil,
        stagnationResetReps: [Int]? = nil,
        stagnationHandled: Bool = false,
        sets: [ActiveSetRow] = [],
        previousSets: [WorkoutSet] = []
    ) {
        self.id = id
        self.exerciseId = exerciseId
        self.variantId = variantId
        self.repRange = repRange
        self.plannedSets = plannedSets
        self.restSeconds = restSeconds
        self.supersetGroup = supersetGroup
        self.note = note
        self.isSkipped = isSkipped
        self.isPlanned = isPlanned
        self.planIndex = planIndex
        self.rationale = rationale
        self.reductionWeight = reductionWeight
        self.stagnationResetWeight = stagnationResetWeight
        self.stagnationResetReps = stagnationResetReps
        self.stagnationHandled = stagnationHandled
        self.sets = sets
        self.previousSets = previousSets
    }

    /// Weeks since the exercise was last done, if that is long enough to pause the progression.
    var breakWeeks: Int? {
        if case .afterBreak(let weeks) = rationale { return weeks }
        return nil
    }

    /// A lighter start after a break that was neither applied nor declined yet.
    var openBreakWeight: Double? {
        breakWeeks == nil || stagnationHandled ? nil : stagnationResetWeight
    }

    /// The weight of the first working set.
    var workingWeight: Double? {
        sets.first { $0.type == .working }?.weight
    }

    /// Index of the first set that is not logged, or `nil` if all sets are logged.
    var nextUnloggedSetIndex: Int? {
        sets.firstIndex { !$0.isCompleted }
    }

    /// Index of the last working set that is not logged, or `nil` if there is none.
    var lastOpenWorkingSetIndex: Int? {
        sets.lastIndex { $0.type == .working && !$0.isCompleted }
    }

    /// Planned warm-up sets that were neither logged nor deleted.
    var openPlannedWarmUpCount: Int {
        sets.filter { $0.isPlannedWarmUp == true && !$0.isCompleted }.count
    }

    /// Weight to load next. Views read it from the item they show: SwiftUI can draw a page with an older item
    /// than the view model already has, so an index from the view model may not exist in `sets`.
    var nextDisplayWeight: Double? {
        nextUnloggedSetIndex.flatMap { sets[$0].weight }
            ?? sets.last { $0.type == .working && $0.weight != nil }?.weight
            ?? sets.first { $0.weight != nil }?.weight
    }
}

/// Snapshot kept for one-tap undo after deleting any set row.
struct DeletedSetUndo: Equatable {
    let exerciseItemId: UUID
    let setIndex: Int
    let row: ActiveSetRow
}

/// Snapshot kept for one-tap undo after removing an exercise from the running workout.
struct RemovedExerciseUndo: Equatable {
    let index: Int
    let item: ActiveExerciseItem
    /// Superset partner that was left alone and therefore lost its group.
    let unlinkedPartnerId: UUID?
}

/// Describes what the rest timer should start after a set is checked off.
struct CompletedSetRestEvent: Equatable {
    let exerciseName: String
    let nextSetLabel: String
    let targetSummary: String
    let restSeconds: Int
    let suppressRest: Bool
}

/// Versioned local draft of an in-progress workout session persisted across app termination.
struct ActiveWorkoutDraft: Codable, Equatable, Sendable {
    static let currentVersion = 1

    var version: Int
    var sessionId: UUID
    var title: String
    var planVersionId: UUID?
    var trainingDayId: UUID?
    var gymId: UUID?
    var startedAt: Date
    var selectedExerciseIndex: Int
    var exercises: [ActiveExerciseItem]
    var restTimerState: RestTimerState
    /// Missing in drafts of older app versions.
    var continuedExerciseId: UUID?
    /// The planned single workout; nil for other workouts and in drafts of older app versions.
    var plannedWorkoutId: UUID?

    init(
        version: Int = Self.currentVersion,
        sessionId: UUID,
        title: String,
        planVersionId: UUID?,
        trainingDayId: UUID?,
        gymId: UUID?,
        startedAt: Date,
        selectedExerciseIndex: Int,
        exercises: [ActiveExerciseItem],
        restTimerState: RestTimerState,
        continuedExerciseId: UUID? = nil,
        plannedWorkoutId: UUID? = nil
    ) {
        self.version = version
        self.sessionId = sessionId
        self.title = title
        self.planVersionId = planVersionId
        self.trainingDayId = trainingDayId
        self.gymId = gymId
        self.startedAt = startedAt
        self.selectedExerciseIndex = selectedExerciseIndex
        self.exercises = exercises
        self.restTimerState = restTimerState
        self.continuedExerciseId = continuedExerciseId
        self.plannedWorkoutId = plannedWorkoutId
    }
}

/// Pure display snapshot pushed to the persistent workout Live Activity.
struct LiveActivityWorkoutSnapshot: Equatable, Sendable {
    var exerciseName: String
    var variantName: String? = nil
    var setLabel: String
    var targetSummary: String
    /// Suggested values, for example "80 kg × 8". Only set when they differ from what checking off would log.
    var suggestionSummary: String? = nil
    var completedSets: Int
    var totalSets: Int
    var canCheckOff: Bool
    var isWorkoutComplete: Bool
}

/// `@MainActor @Observable` view model driving a guided plan workout or free workout.
/// All progression math is delegated to `GymCore.ProgressionEngine`.
@MainActor
@Observable
final class ActiveWorkoutViewModel {
    let sessionId: UUID
    let planVersionId: UUID?
    let trainingDayId: UUID?
    /// The planned single workout that is done once the session is saved. Its name is the title.
    let plannedWorkoutId: UUID?
    private(set) var title: String
    let gymId: UUID?
    let startedAt: Date
    let now: @Sendable () -> Date

    var exercises: [ActiveExerciseItem] {
        didSet { stateRevision += 1 }
    }
    var selectedExerciseIndex: Int = 0 {
        didSet { stateRevision += 1 }
    }
    private(set) var stateRevision: Int = 0
    /// Exercise of the last logged set, or its superset partner whose turn it is. The Live Activity goes on from here,
    /// no matter which exercise is open in the app.
    private var continuedExerciseId: UUID?
    var undoDeletedSet: DeletedSetUndo?
    private(set) var undoRemovedExercise: RemovedExerciseUndo?
    var lastAnnouncement: String = ""
    /// Asks once at the start how to continue after a break. Not part of the draft, because every exercise keeps
    /// its own suggestion.
    var showsBreakNotice = false

    /// Callback fired when a set is checked off (used by Issue #11 rest timer).
    var onSetRestEvent: ((CompletedSetRestEvent) -> Void)?

    var isFreeWorkout: Bool {
        planVersionId == nil && trainingDayId == nil
    }

    var currentExercise: ActiveExerciseItem? {
        guard exercises.indices.contains(selectedExerciseIndex) else { return nil }
        return exercises[selectedExerciseIndex]
    }

    var completedSetCount: Int {
        exercises
            .flatMap(\.sets)
            .filter(\.isCompleted)
            .count
    }

    var completedWorkingSetCount: Int {
        exercises
            .flatMap(\.sets)
            .filter { $0.type == .working && $0.isCompleted }
            .count
    }

    /// Of a skipped exercise only the sets that were already logged count.
    var totalWorkingSetCount: Int {
        exercises.reduce(0) { total, item in
            total
                + item.sets.filter { $0.type == .working && ($0.isCompleted || !item.isSkipped) }
                .count
        }
    }

    /// Per UX decision, a completed plan workout cannot be discarded from the finish dialog.
    /// Sets and exercises added during the workout make it incomplete again until they are logged.
    var canDiscard: Bool {
        let active = exercises.filter { !$0.isSkipped }
        guard active.contains(where: \.isPlanned) else { return true }
        return active.contains { item in
            let working = item.sets.filter { $0.type == .working }
            return working.isEmpty || !working.allSatisfy(\.isCompleted)
        }
    }

    init(
        sessionId: UUID = UUID(),
        title: String,
        planVersionId: UUID?,
        trainingDayId: UUID?,
        plannedWorkoutId: UUID? = nil,
        gymId: UUID?,
        startedAt: Date,
        exercises: [ActiveExerciseItem],
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.sessionId = sessionId
        self.title = title
        self.planVersionId = planVersionId
        self.trainingDayId = trainingDayId
        self.plannedWorkoutId = plannedWorkoutId
        self.gymId = gymId
        self.startedAt = startedAt
        self.exercises = exercises
        self.now = now
    }

    /// Builds a view model for a rotating plan training day using `GymStore` history & `ProgressionEngine`.
    static func startPlanDay(
        day: TrainingDay,
        planVersionId: UUID,
        gymId: UUID?,
        store: GymStore
    ) -> ActiveWorkoutViewModel {
        startPlanned(
            day: day,
            planVersionId: planVersionId,
            trainingDayId: day.id,
            plannedWorkoutId: nil,
            gymId: gymId,
            store: store
        )
    }

    /// Builds a view model for a planned single workout. Like a free workout it belongs to no plan day.
    static func startPlannedWorkout(_ workout: PlannedWorkout, gymId: UUID?, store: GymStore)
        -> ActiveWorkoutViewModel
    {
        startPlanned(
            day: TrainingDay(name: workout.name, exercises: workout.exercises),
            planVersionId: nil,
            trainingDayId: nil,
            plannedWorkoutId: workout.id,
            gymId: gymId,
            store: store
        )
    }

    private static func startPlanned(
        day: TrainingDay,
        planVersionId: UUID?,
        trainingDayId: UUID?,
        plannedWorkoutId: UUID?,
        gymId: UUID?,
        store: GymStore
    ) -> ActiveWorkoutViewModel {
        let items = day.workoutExercises.enumerated().map { index, planEx in
            var item = buildExerciseItem(
                exerciseId: planEx.exerciseId,
                repRange: planEx.repRange,
                plannedSets: planEx.sets,
                restSeconds: store.snapshot.exercises.restSeconds(of: planEx),
                supersetGroup: planEx.supersetGroup,
                note: planEx.note,
                isPlanned: true,
                gymId: gymId,
                trainingDayId: trainingDayId,
                store: store
            )
            item.planIndex = index
            item.restOverride = planEx.restSeconds
            addPlannedWarmUps(planEx.warmUpSets, to: &item, gymId: gymId, store: store)
            return item
        }
        let viewModel = ActiveWorkoutViewModel(
            title: day.name,
            planVersionId: planVersionId,
            trainingDayId: trainingDayId,
            plannedWorkoutId: plannedWorkoutId,
            gymId: gymId,
            startedAt: store.now(),
            exercises: items,
            now: store.now
        )
        viewModel.showsBreakNotice = items.contains { $0.openBreakWeight != nil }
        return viewModel
    }

    private static var freeWorkoutTitle: String { String(appLocalized: "Free workout") }

    /// The title of a free workout is stored when it starts, so it has to follow the app language.
    func applyLanguageChange() {
        guard isFreeWorkout, plannedWorkoutId == nil else { return }
        title = Self.freeWorkoutTitle
    }

    /// Builds an empty free workout session (`planVersionId == nil`, `trainingDayId == nil`).
    static func startFreeWorkout(
        gymId: UUID?,
        store: GymStore
    ) -> ActiveWorkoutViewModel {
        ActiveWorkoutViewModel(
            title: freeWorkoutTitle,
            planVersionId: nil,
            trainingDayId: nil,
            gymId: gymId,
            startedAt: store.now(),
            exercises: [],
            now: store.now
        )
    }

    static func buildExerciseItem(
        exerciseId: UUID,
        repRange: RepRange = .hypertrophy,
        plannedSets: Int = 3,
        restSeconds: Int,
        supersetGroup: Int? = nil,
        note: String? = nil,
        isPlanned: Bool,
        gymId: UUID?,
        trainingDayId: UUID?,
        store: GymStore
    ) -> ActiveExerciseItem {
        let variant = VariantResolver.preferredVariant(
            for: exerciseId,
            in: gymId,
            trainingDayId: trainingDayId,
            from: store.snapshot.variants,
            sessions: store.snapshot.sessions
        )
        return populateItem(
            exerciseId: exerciseId,
            variant: variant,
            repRange: repRange,
            plannedSets: plannedSets,
            restSeconds: restSeconds,
            supersetGroup: supersetGroup,
            note: note,
            isPlanned: isPlanned,
            gymId: gymId,
            trainingDayId: trainingDayId,
            store: store
        )
    }

    private static func populateItem(
        exerciseId: UUID,
        variant: Variant?,
        repRange: RepRange,
        plannedSets: Int,
        restSeconds: Int,
        supersetGroup: Int?,
        note: String?,
        isPlanned: Bool,
        gymId: UUID?,
        trainingDayId: UUID?,
        store: GymStore
    ) -> ActiveExerciseItem {
        guard let variant else {
            let emptyRows = (0..<max(1, plannedSets)).map { _ in
                ActiveSetRow(type: .working, weight: nil, reps: repRange.min)
            }
            return ActiveExerciseItem(
                exerciseId: exerciseId,
                variantId: nil,
                repRange: repRange,
                plannedSets: plannedSets,
                restSeconds: restSeconds,
                supersetGroup: supersetGroup,
                note: note,
                isSkipped: false,
                isPlanned: isPlanned,
                rationale: .noHistory,
                sets: emptyRows,
                previousSets: []
            )
        }

        let history = store.history(forVariant: variant.id, onTrainingDay: trainingDayId)
        let unit = store.weightUnit(forGym: gymId)
        let setCount = max(1, plannedSets)
        let suggestion =
            store.suggestsWeights
            ? ProgressionEngine.suggestNextSession(
                variant: variant,
                repRange: repRange,
                plannedSets: plannedSets,
                history: history,
                unit: unit,
                trainingBreak: store.snapshot.sessions.trainingBreak(
                    ofExercise: exerciseId,
                    exercises: store.snapshot.exercises,
                    variants: store.snapshot.variants,
                    now: store.now()
                ),
                options: store.progressionOptions
            ) : nil

        let rows: [ActiveSetRow]
        if let suggestion {
            rows = (0..<setCount).map { index in
                let suggestedW = suggestion.weight(ofSet: index)
                let suggestedR: Int = {
                    if let list = suggestion.targetReps, index < list.count {
                        return list[index]
                    }
                    return repRange.min
                }()
                return ActiveSetRow(
                    type: .working,
                    weight: suggestedW,
                    reps: suggestedR,
                    suggestedWeight: suggestedW,
                    suggestedReps: suggestedR,
                    isCompleted: false
                )
            }
        } else {
            let last = ProgressionEngine.repeatLastSession(
                variant: variant,
                plannedSets: setCount,
                history: history,
                unit: unit
            )
            rows = (0..<setCount).map { index in
                let set = last.indices.contains(index) ? last[index] : nil
                return ActiveSetRow(
                    type: .working,
                    weight: set?.weight,
                    reps: set?.reps ?? repRange.min
                )
            }
        }

        return ActiveExerciseItem(
            exerciseId: exerciseId,
            variantId: variant.id,
            repRange: repRange,
            plannedSets: plannedSets,
            restSeconds: restSeconds,
            supersetGroup: supersetGroup,
            note: note,
            isSkipped: false,
            isPlanned: isPlanned,
            rationale: suggestion?.rationale ?? .noHistory,
            stagnationResetWeight: suggestion?.resetWeight,
            stagnationResetReps: suggestion?.resetReps,
            stagnationHandled: false,
            sets: rows,
            previousSets: history.last ?? []
        )
    }

    // MARK: - Sequential check-off

    /// Returns the index of the first unlogged set in `exerciseIndex`, or `nil` if all sets are logged.
    func nextUnloggedSetIndex(for exerciseIndex: Int) -> Int? {
        guard exercises.indices.contains(exerciseIndex) else { return nil }
        return exercises[exerciseIndex].nextUnloggedSetIndex
    }

    /// A set belongs to a variant, so nothing can be logged before one is chosen.
    func canCheckOff(exerciseIndex: Int, setIndex: Int) -> Bool {
        guard exercises.indices.contains(exerciseIndex),
            exercises[exerciseIndex].sets.indices.contains(setIndex)
        else { return false }
        let row = exercises[exerciseIndex].sets[setIndex]
        if row.isCompleted { return true }  // tapping logged green checkmark resets it
        return exercises[exerciseIndex].variantId != nil
            && nextUnloggedSetIndex(for: exerciseIndex) == setIndex
    }

    /// Weight a new entry is compared with to notice typing mistakes.
    func referenceWeight(exerciseIndex: Int, setIndex: Int) -> Double? {
        guard exercises.indices.contains(exerciseIndex) else { return nil }
        let item = exercises[exerciseIndex]
        if item.sets.indices.contains(setIndex), let suggested = item.sets[setIndex].suggestedWeight
        {
            return suggested
        }
        return item.sets.last { $0.type == .working && $0.isCompleted }?.weight
            ?? item.previousSets.compactMap(\.weight).max()
    }

    func toggleCheckOff(exerciseIndex: Int, setIndex: Int, store: GymStore) {
        guard exercises.indices.contains(exerciseIndex),
            exercises[exerciseIndex].sets.indices.contains(setIndex)
        else { return }

        let currentlyCompleted = exercises[exerciseIndex].sets[setIndex].isCompleted
        if currentlyCompleted {
            exercises[exerciseIndex].sets[setIndex].isCompleted = false
            recomputeRule4Reduction(exerciseIndex: exerciseIndex, store: store)
            return
        }

        guard canCheckOff(exerciseIndex: exerciseIndex, setIndex: setIndex) else { return }
        exercises[exerciseIndex].sets[setIndex].isCompleted = true
        continuedExerciseId = exercises[exerciseIndex].id
        dismissUndo()
        recomputeRule4Reduction(exerciseIndex: exerciseIndex, store: store)
        carryLoggedWeightForward(exerciseIndex: exerciseIndex)

        let row = exercises[exerciseIndex].sets[setIndex]
        let exName =
            store.snapshot.exercises.first(where: { $0.id == exercises[exerciseIndex].exerciseId })?
            .name ?? ""
        lastAnnouncement = String(appLocalized: "Set logged for \(exName)")

        if row.type == .working {
            handleSupersetAlternationAndRest(exerciseIndex: exerciseIndex, store: store)
        } else {
            let restSeconds = ProgressionEngine.restSecondsAfterWarmUp(
                exerciseRestSeconds: exercises[exerciseIndex].restSeconds
            )
            onSetRestEvent?(
                restEvent(
                    restSeconds: restSeconds,
                    suppressRest: restSeconds <= 0 || !hasOpenWorkingSet,
                    store: store
                )
            )
        }
    }

    /// Updates values for a set row and optionally checks it off (if it is the next unlogged set).
    func updateSet(
        exerciseIndex: Int,
        setIndex: Int,
        weight: Double?,
        reps: Int?,
        rir: Int?,
        confirmCheckOff: Bool,
        store: GymStore
    ) {
        guard exercises.indices.contains(exerciseIndex),
            exercises[exerciseIndex].sets.indices.contains(setIndex)
        else { return }
        exercises[exerciseIndex].sets[setIndex].weight = weight
        exercises[exerciseIndex].sets[setIndex].reps = reps
        exercises[exerciseIndex].sets[setIndex].rir = rir
        recomputeRule4Reduction(exerciseIndex: exerciseIndex, store: store)
        carryLoggedWeightForward(exerciseIndex: exerciseIndex)

        if confirmCheckOff && !exercises[exerciseIndex].sets[setIndex].isCompleted
            && canCheckOff(exerciseIndex: exerciseIndex, setIndex: setIndex)
        {
            toggleCheckOff(exerciseIndex: exerciseIndex, setIndex: setIndex, store: store)
        }
    }

    /// Without a suggestion, open working sets start with the weight of the last logged working set.
    /// Weights the user already entered for a later set stay untouched.
    private func carryLoggedWeightForward(exerciseIndex: Int) {
        let sets = exercises[exerciseIndex].sets
        guard let lastLogged = sets.lastIndex(where: { $0.type == .working && $0.isCompleted }),
            let weight = sets[lastLogged].weight
        else { return }
        for index in sets.indices.dropFirst(lastLogged + 1) {
            let row = sets[index]
            guard row.type == .working, row.suggestedWeight == nil,
                row.weight == nil || row.weight == row.prefilledWeight
            else { continue }
            exercises[exerciseIndex].sets[index].weight = weight
            exercises[exerciseIndex].sets[index].prefilledWeight = weight
        }
    }

    /// Rule 4: lowers the open working sets while a completed working set is below `repMin`, and raises their
    /// repetitions to at least `repMin`. Once that set was corrected they get their former values back. Values the
    /// user entered stay untouched.
    private func recomputeRule4Reduction(exerciseIndex: Int, store: GymStore) {
        guard exercises.indices.contains(exerciseIndex),
            let variantId = exercises[exerciseIndex].variantId,
            let variant = store.snapshot.variants.first(where: { $0.id == variantId })
        else { return }

        let completedSets = exercises[exerciseIndex].sets
            .filter { $0.isCompleted }
            .map { WorkoutSet(type: $0.type, weight: $0.weight, reps: $0.reps, rir: $0.rir) }
        let openIndices = exercises[exerciseIndex].sets.indices.filter {
            let row = exercises[exerciseIndex].sets[$0]
            return row.type == .working && !row.isCompleted
        }
        for index in openIndices { exercises[exerciseIndex].sets[index].undoReduction() }
        exercises[exerciseIndex].reductionWeight = nil

        let planned = openIndices.map { index in
            let row = exercises[exerciseIndex].sets[index]
            return SetTarget(weight: row.suggestedWeight, reps: row.suggestedReps)
        }
        let repRange = exercises[exerciseIndex].repRange
        let unit = store.weightUnit(forGym: gymId)
        guard store.suggestsWeights,
            let reducedWeight = ProgressionEngine.suggestNextSetWeight(
                variant: variant,
                repRange: repRange,
                currentSessionSets: completedSets,
                unit: unit
            ),
            let targets = ProgressionEngine.suggestRemainingSets(
                variant: variant,
                repRange: repRange,
                currentSessionSets: completedSets,
                plannedSets: planned,
                unit: unit
            )
        else { return }
        for (index, target) in zip(openIndices, targets) {
            exercises[exerciseIndex].sets[index].reduce(to: target)
        }
        // Sets that were planned lighter anyway are not adjusted.
        if targets.isEmpty || zip(targets, planned).contains(where: { $0.weight != $1.weight }) {
            exercises[exerciseIndex].reductionWeight = reducedWeight
        }
    }

    // MARK: - Warm-ups, working sets, delete & undo

    func addWarmUpSet(exerciseIndex: Int, store: GymStore) {
        guard exercises.indices.contains(exerciseIndex) else { return }
        Self.addWarmUpSet(to: &exercises[exerciseIndex], gymId: gymId, store: store)
    }

    private static func addWarmUpSet(
        to item: inout ActiveExerciseItem,
        isPlanned: Bool = false,
        gymId: UUID?,
        store: GymStore
    ) {
        let existingWarmUps = item.sets.filter { $0.type == .warmUp }.count
        var row = warmUpRow(after: existingWarmUps, of: item, gymId: gymId, store: store)
        if isPlanned { row.isPlannedWarmUp = true }
        // Insert after existing warm-up sets so warm-ups stay grouped at the top.
        item.sets.insert(row, at: min(existingWarmUps, item.sets.count))
    }

    /// A warm-up set derived from the first working set of `item`, following `count` other warm-up sets.
    private static func warmUpRow(
        after count: Int,
        of item: ActiveExerciseItem,
        gymId: UUID?,
        store: GymStore
    ) -> ActiveSetRow {
        let firstWorkingWeight = item.sets.first(where: { $0.type == .working })?.weight
        let variant = item.variantId.flatMap { id in
            store.snapshot.variants.first(where: { $0.id == id })
        }
        guard let variant, let workingWeight = firstWorkingWeight, variant.weightKind != .bodyweight
        else {
            return ActiveSetRow(
                type: .warmUp,
                weight: nil,
                reps: 8,
                suggestedReps: store.suggestsWeights ? 8 : nil
            )
        }
        let suggestion = ProgressionEngine.suggestWarmUpSet(
            workingWeight: workingWeight,
            variant: variant,
            existingWarmUpCount: count,
            unit: store.weightUnit(forGym: gymId)
        )
        return ActiveSetRow(
            type: .warmUp,
            weight: suggestion.weight,
            reps: suggestion.reps,
            suggestedWeight: store.suggestsWeights ? suggestion.weight : nil,
            suggestedReps: store.suggestsWeights ? suggestion.reps : nil
        )
    }

    /// Puts the warm-up sets of the plan before the working sets.
    private static func addPlannedWarmUps(
        _ count: Int,
        to item: inout ActiveExerciseItem,
        gymId: UUID?,
        store: GymStore
    ) {
        for _ in 0..<max(0, count) {
            addWarmUpSet(to: &item, isPlanned: true, gymId: gymId, store: store)
        }
    }

    /// Adds a working set with the values of the last one. With suggestions it aims for at least the lower end of the
    /// target range and follows a reduction.
    func addWorkingSet(exerciseIndex: Int, store: GymStore) {
        guard exercises.indices.contains(exerciseIndex) else { return }
        let lastWorking = exercises[exerciseIndex].sets.last(where: { $0.type == .working })
        // A weight taken over from the last session stays when an earlier set is logged with another one.
        let followsLoggedWeight =
            lastWorking?.suggestedWeight == nil
            && (exercises[exerciseIndex].previousSets.isEmpty
                || lastWorking?.prefilledWeight != nil)
        // An own weight that was already logged is the plan for the new set, so a reduction applies to it.
        let repeatsOwnWeight =
            lastWorking?.isCompleted == true && lastWorking?.suggestedWeight != nil
            && lastWorking?.weight != lastWorking?.suggestedWeight
        let repMin = exercises[exerciseIndex].repRange.min
        let lowestReps = store.suggestsWeights ? repMin : 0
        let row = ActiveSetRow(
            type: .working,
            weight: lastWorking?.weight ?? lastWorking?.suggestedWeight,
            reps: max(lastWorking?.reps ?? repMin, lowestReps),
            suggestedWeight: repeatsOwnWeight ? lastWorking?.weight : lastWorking?.suggestedWeight,
            suggestedReps: lastWorking?.suggestedReps.map { max($0, lowestReps) },
            prefilledWeight: followsLoggedWeight ? lastWorking?.weight : nil,
            beforeReduction: repeatsOwnWeight ? nil : lastWorking?.beforeReduction
        )
        exercises[exerciseIndex].sets.append(row)
        exercises[exerciseIndex].plannedSets += 1
        recomputeRule4Reduction(exerciseIndex: exerciseIndex, store: store)
    }

    private func weightKind(ofExerciseAt index: Int, store: GymStore) -> WeightKind {
        let variantId = exercises[index].variantId
        return store.snapshot.variants.first { $0.id == variantId }?.weightKind ?? .absolute
    }

    func deleteSet(exerciseIndex: Int, setIndex: Int, store: GymStore) {
        guard exercises.indices.contains(exerciseIndex),
            exercises[exerciseIndex].sets.indices.contains(setIndex)
        else { return }
        let removed = exercises[exerciseIndex].sets.remove(at: setIndex)
        // Otherwise the set would come back when the variant or the exercise changes.
        if removed.type == .working { exercises[exerciseIndex].plannedSets -= 1 }
        undoRemovedExercise = nil
        undoDeletedSet = DeletedSetUndo(
            exerciseItemId: exercises[exerciseIndex].id,
            setIndex: setIndex,
            row: removed
        )
        recomputeRule4Reduction(exerciseIndex: exerciseIndex, store: store)
    }

    /// Takes the last open working set away. Logged sets and warm-ups stay.
    func deleteLastOpenWorkingSet(exerciseIndex: Int, store: GymStore) {
        guard exercises.indices.contains(exerciseIndex),
            let setIndex = exercises[exerciseIndex].lastOpenWorkingSetIndex
        else { return }
        deleteSet(exerciseIndex: exerciseIndex, setIndex: setIndex, store: store)
    }

    func restoreDeletedSet(store: GymStore) {
        guard let undo = undoDeletedSet,
            let exerciseIndex = exercises.firstIndex(where: { $0.id == undo.exerciseItemId })
        else { return }
        let targetIndex = min(undo.setIndex, exercises[exerciseIndex].sets.count)
        exercises[exerciseIndex].sets.insert(undo.row, at: targetIndex)
        if undo.row.type == .working { exercises[exerciseIndex].plannedSets += 1 }
        undoDeletedSet = nil
        recomputeRule4Reduction(exerciseIndex: exerciseIndex, store: store)
    }

    func dismissUndo() {
        undoDeletedSet = nil
        undoRemovedExercise = nil
    }

    // MARK: - Remove exercise & undo (session only, never mutates the plan)

    /// Removes an exercise including its logged sets from the session. `restoreRemovedExercise` brings it back.
    func removeExercise(at index: Int) {
        guard exercises.indices.contains(index) else { return }
        let selectedId = currentExercise?.id
        let removed = exercises.remove(at: index)

        var unlinkedPartnerId: UUID?
        if let group = removed.supersetGroup {
            let partners = exercises.indices.filter { exercises[$0].supersetGroup == group }
            if partners.count == 1 {
                exercises[partners[0]].supersetGroup = nil
                unlinkedPartnerId = exercises[partners[0]].id
            }
        }

        if let selectedId, let newIndex = exercises.firstIndex(where: { $0.id == selectedId }) {
            selectedExerciseIndex = newIndex
        } else {
            // The selected exercise is gone: focus the one that moved into its place, or the new last one.
            selectedExerciseIndex = max(0, min(index, exercises.count - 1))
        }
        undoDeletedSet = nil
        undoRemovedExercise = RemovedExerciseUndo(
            index: index,
            item: removed,
            unlinkedPartnerId: unlinkedPartnerId
        )
    }

    func restoreRemovedExercise() {
        guard let undo = undoRemovedExercise else { return }
        var item = undo.item
        if let group = item.supersetGroup {
            if let partnerId = undo.unlinkedPartnerId,
                let partner = exercises.firstIndex(where: {
                    $0.id == partnerId && $0.supersetGroup == nil
                }),
                !exercises.contains(where: { $0.supersetGroup == group })
            {
                exercises[partner].supersetGroup = group
            } else if !exercises.contains(where: { $0.supersetGroup == group }) {
                item.supersetGroup = nil
            }
        }
        let index = min(undo.index, exercises.count)
        exercises.insert(item, at: index)
        selectedExerciseIndex = index
        // The partners can have moved away from the old place in the meantime.
        exercises.unlinkSeparatedExercises()
        undoRemovedExercise = nil
    }

    // MARK: - Session-level supersets (never mutates saved plan)

    func supersetPartnerIndices(for exerciseIndex: Int) -> [Int] {
        guard exercises.indices.contains(exerciseIndex),
            let group = exercises[exerciseIndex].supersetGroup
        else { return [] }
        return exercises.indices.filter {
            exercises[$0].supersetGroup == group && !exercises[$0].isSkipped
        }
    }

    func pillLabel(for index: Int) -> String {
        exercises.indices.contains(index) ? exercises.supersetLabels[index] : ""
    }

    func splitSuperset(exerciseIndex: Int) {
        guard exercises.indices.contains(exerciseIndex),
            let group = exercises[exerciseIndex].supersetGroup
        else { return }
        exercises[exerciseIndex].supersetGroup = nil
        // If only one exercise remains in that group, clear its group label too.
        let remaining = exercises.indices.filter { exercises[$0].supersetGroup == group }
        if remaining.count == 1 {
            exercises[remaining[0]].supersetGroup = nil
        }
        keepingSelection { $0.gatherSupersets() }
    }

    /// Links two exercises and brings them next to each other, so that the order matches how they are done.
    func linkSuperset(indexA: Int, indexB: Int) {
        keepingSelection { $0.linkSuperset(indexA, with: indexB) }
    }

    private func handleSupersetAlternationAndRest(exerciseIndex: Int, store: GymStore) {
        let partners = supersetPartnerIndices(for: exerciseIndex)
        var isLastInRound = true
        if partners.count >= 2, let position = partners.firstIndex(of: exerciseIndex) {
            isLastInRound = position == partners.count - 1
            let nextPartner = partners[(position + 1) % partners.count]
            if nextUnloggedSetIndex(for: nextPartner) != nil {
                selectedExerciseIndex = nextPartner
                continuedExerciseId = exercises[nextPartner].id
            }
        }
        let restSeconds = exercises[exerciseIndex].restSeconds
        onSetRestEvent?(
            restEvent(
                restSeconds: restSeconds,
                suppressRest: restSeconds <= 0 || !isLastInRound || !hasOpenWorkingSet,
                store: store
            )
        )
    }

    /// Rest before the next set of the workout, which can belong to another exercise.
    private func restEvent(restSeconds: Int, suppressRest: Bool, store: GymStore)
        -> CompletedSetRestEvent
    {
        let next = currentLiveActivitySnapshot(store: store)
        let current = store.snapshot.exercises.first { $0.id == currentExercise?.exerciseId }
        return CompletedSetRestEvent(
            exerciseName: next.isWorkoutComplete ? current?.name ?? "" : next.exerciseName,
            nextSetLabel: next.setLabel,
            targetSummary: next.targetSummary,
            restSeconds: restSeconds,
            suppressRest: suppressRest
        )
    }

    /// Whether any non-skipped exercise still has a working set to log. After the last one no rest is needed.
    private var hasOpenWorkingSet: Bool {
        exercises.contains { item in
            !item.isSkipped && item.sets.contains { $0.type == .working && !$0.isCompleted }
        }
    }

    /// Rest to start on request with the current exercise's rest duration, for example after skipping a rest.
    func manualRestEvent(store: GymStore) -> CompletedSetRestEvent? {
        guard let item = currentExercise else { return nil }
        return restEvent(restSeconds: item.restSeconds, suppressRest: false, store: store)
    }

    /// "Warm-up" or the position among the planned working sets, for example "Set 3/4".
    private func setLabel(in sets: [ActiveSetRow], at index: Int) -> String {
        if sets[index].type == .warmUp {
            return String(appLocalized: "Warm-up")
        }
        let ordinal = sets[...index].filter { $0.type == .working }.count
        let total = sets.filter { $0.type == .working }.count
        return String(appLocalized: "Set \(ordinal)/\(total)")
    }

    /// Returns the index of another non-skipped exercise that still has an unlogged working set,
    /// searching forward from `index` first and wrapping around.
    func nextOpenExerciseIndex(after index: Int) -> Int? {
        guard !exercises.isEmpty else { return nil }
        let count = exercises.count
        for offset in 1..<count {
            let candidate = (index + offset) % count
            let item = exercises[candidate]
            if item.isSkipped { continue }
            let hasOpenWorking = item.sets.contains { $0.type == .working && !$0.isCompleted }
            if hasOpenWorking {
                return candidate
            }
        }
        return nil
    }

    // MARK: - On-the-fly gym variant assignment, add, reorder, skip

    func assignVariant(_ variant: Variant, toExerciseAt index: Int, store: GymStore) {
        guard exercises.indices.contains(index) else { return }
        let current = exercises[index]
        exercises[index] = Self.populateItem(
            exerciseId: current.exerciseId,
            variant: variant,
            repRange: current.repRange,
            plannedSets: current.plannedSets,
            restSeconds: current.restSeconds,
            supersetGroup: current.supersetGroup,
            note: current.note,
            isPlanned: current.isPlanned,
            gymId: gymId,
            trainingDayId: trainingDayId,
            store: store
        )
        exercises[index].planIndex = current.planIndex
        exercises[index].restOverride = current.restOverride
        Self.addPlannedWarmUps(
            current.openPlannedWarmUpCount,
            to: &exercises[index],
            gymId: gymId,
            store: store
        )
    }

    /// Whether switching the variant has to be clear about the sets that were already logged with the current one.
    func hasLoggedSets(exerciseIndex: Int) -> Bool {
        exercises.indices.contains(exerciseIndex)
            && exercises[exerciseIndex].sets.contains(where: \.isCompleted)
    }

    /// Uses another variant from now on. Sets already logged stay with the variant they were done with.
    func continueWithVariant(_ variant: Variant, forExerciseAt index: Int, store: GymStore) {
        guard exercises.indices.contains(index) else { return }
        let current = exercises[index]
        let loggedWorkingCount = current.sets.filter { $0.isCompleted && $0.type == .working }.count
        let newItem = Self.populateItem(
            exerciseId: current.exerciseId,
            variant: variant,
            repRange: current.repRange,
            plannedSets: max(1, current.plannedSets - loggedWorkingCount),
            restSeconds: current.restSeconds,
            supersetGroup: current.supersetGroup,
            note: hasLoggedSets(exerciseIndex: index) ? nil : current.note,
            isPlanned: current.isPlanned,
            gymId: gymId,
            trainingDayId: trainingDayId,
            store: store
        )
        replaceOpenSets(ofExerciseAt: index, with: newItem, store: store)
    }

    /// Updates the exercise's variant after mid-workout editing or switching, including the sets already logged.
    /// Open sets get the suggestion of the new variant.
    func refreshVariant(_ variant: Variant, forExerciseAt index: Int, store: GymStore) {
        guard exercises.indices.contains(index) else { return }
        let current = exercises[index]
        guard current.variantId != variant.id else {
            recomputeRule4Reduction(exerciseIndex: index, store: store)
            return
        }
        assignVariant(variant, toExerciseAt: index, store: store)
        guard current.sets.contains(where: \.isCompleted) else { return }

        let suggestions = exercises[index].sets.filter { $0.type == .working }
        var workingOrdinal = 0
        exercises[index].sets = current.sets.map { row in
            guard row.type == .working else { return row }
            let suggestion = suggestions[min(workingOrdinal, suggestions.count - 1)]
            workingOrdinal += 1
            guard !row.isCompleted else { return row }
            return ActiveSetRow(
                id: row.id,
                type: .working,
                weight: suggestion.weight,
                reps: suggestion.reps,
                suggestedWeight: suggestion.suggestedWeight,
                suggestedReps: suggestion.suggestedReps
            )
        }
        refreshPlannedWarmUps(exerciseIndex: index, store: store)
        recomputeRule4Reduction(exerciseIndex: index, store: store)
        carryLoggedWeightForward(exerciseIndex: index)
    }

    /// Derives the open warm-up sets of the plan again after the variant or the weight changed.
    private func refreshPlannedWarmUps(
        exerciseIndex: Int,
        keepsEdited: Bool = false,
        store: GymStore
    ) {
        let item = exercises[exerciseIndex]
        let warmUps = item.sets.indices.filter { item.sets[$0].type == .warmUp }
        for (position, index) in warmUps.enumerated()
        where item.sets[index].isPlannedWarmUp == true && !item.sets[index].isCompleted {
            let current = item.sets[index]
            let isEdited =
                current.weight != current.suggestedWeight || current.reps != current.suggestedReps
            if keepsEdited && isEdited { continue }
            let row = Self.warmUpRow(after: position, of: item, gymId: gymId, store: store)
            exercises[exerciseIndex].sets[index].weight = row.weight
            exercises[exerciseIndex].sets[index].reps = row.reps
            exercises[exerciseIndex].sets[index].suggestedWeight = row.suggestedWeight
            exercises[exerciseIndex].sets[index].suggestedReps = row.suggestedReps
        }
    }

    /// Changes target and rest for this session only. Open sets that were not edited get the new suggestion.
    func updateTarget(exerciseIndex: Int, repRange: RepRange, restSeconds: Int, store: GymStore) {
        guard exercises.indices.contains(exerciseIndex) else { return }
        updateRest(exerciseIndex: exerciseIndex, seconds: restSeconds)
        guard repRange != exercises[exerciseIndex].repRange else { return }
        refillOpenSets(exerciseIndex: exerciseIndex, repRange: repRange, store: store)
    }

    /// Changes the rest of the exercise for this session only, from the next rest on. Plan and exercise stay as they are.
    func updateRest(exerciseIndex: Int, seconds: Int) {
        guard exercises.indices.contains(exerciseIndex),
            exercises[exerciseIndex].restSeconds != seconds
        else { return }
        exercises[exerciseIndex].restSeconds = seconds
        exercises[exerciseIndex].restOverride = seconds
    }

    /// Applies the setting for suggestions to the running workout. Open sets that were not edited switch between
    /// the suggestion and the values of the last session.
    func applySuggestionSetting(store: GymStore) {
        for index in exercises.indices {
            refillOpenSets(exerciseIndex: index, repRange: exercises[index].repRange, store: store)
        }
    }

    private func refillOpenSets(exerciseIndex: Int, repRange: RepRange, store: GymStore) {
        let old = exercises[exerciseIndex]
        let variant = store.snapshot.variants.first { $0.id == old.variantId }
        let fresh = Self.populateItem(
            exerciseId: old.exerciseId,
            variant: variant,
            repRange: repRange,
            plannedSets: old.plannedSets,
            restSeconds: old.restSeconds,
            supersetGroup: old.supersetGroup,
            note: old.note,
            isPlanned: old.isPlanned,
            gymId: gymId,
            trainingDayId: trainingDayId,
            store: store
        )
        var updated = old
        updated.repRange = repRange
        updated.rationale = fresh.rationale
        updated.stagnationResetWeight = fresh.stagnationResetWeight
        updated.stagnationResetReps = fresh.stagnationResetReps
        let workingIndices = old.sets.indices.filter { old.sets[$0].type == .working }
        let lastSession =
            variant.map {
                ProgressionEngine.repeatLastSession(
                    variant: $0,
                    plannedSets: workingIndices.count,
                    history: store.history(
                        forVariant: $0.id,
                        onTrainingDay: trainingDayId
                    ),
                    unit: store.weightUnit(forGym: gymId)
                )
            } ?? []
        for (ordinal, index) in workingIndices.enumerated() where !old.sets[index].isCompleted {
            let row = old.sets[index]
            let suggestion = fresh.sets[min(ordinal, fresh.sets.count - 1)]
            // Sets without suggested repetitions were filled without a suggestion.
            let last = lastSession.indices.contains(ordinal) ? lastSession[ordinal] : nil
            let filledWeight = row.suggestedReps == nil ? last?.weight : row.suggestedWeight
            if row.weight == filledWeight {
                updated.sets[index].weight = suggestion.weight
            }
            if row.reps == row.suggestedReps ?? last?.reps ?? old.repRange.min {
                updated.sets[index].reps = suggestion.reps
            }
            updated.sets[index].suggestedWeight = suggestion.suggestedWeight
            updated.sets[index].suggestedReps = suggestion.suggestedReps
            updated.sets[index].beforeReduction = nil
        }
        if !store.suggestsWeights {
            for index in updated.sets.indices where updated.sets[index].type == .warmUp {
                updated.sets[index].suggestedWeight = nil
                updated.sets[index].suggestedReps = nil
            }
        }
        exercises[exerciseIndex] = updated
        recomputeRule4Reduction(exerciseIndex: exerciseIndex, store: store)
    }

    /// Applies the suggested reset or lighter start. Sets that are planned even lighter keep their weight. Open planned
    /// warm-up sets follow the new weight, unless they were edited.
    func applyStagnationReset(exerciseIndex: Int, store: GymStore) {
        guard exercises.indices.contains(exerciseIndex) else { return }
        var item = exercises[exerciseIndex]
        let kind = weightKind(ofExerciseAt: exerciseIndex, store: store)
        let workingIndices = item.sets.indices.filter { item.sets[$0].type == .working }
        for (ordinal, index) in workingIndices.enumerated() where !item.sets[index].isCompleted {
            if let resetWeight = item.stagnationResetWeight {
                let weight = ProgressionEngine.lighterLoad(
                    item.sets[index].suggestedWeight,
                    resetWeight,
                    kind: kind
                )
                item.sets[index].weight = weight
                item.sets[index].suggestedWeight = weight
                item.sets[index].beforeReduction = nil
            } else if let resetReps = item.stagnationResetReps {
                // The weight stays, so a reduction can still be undone.
                let reps = ordinal < resetReps.count ? resetReps[ordinal] : item.repRange.min
                item.sets[index].reps = reps
                item.sets[index].suggestedReps = reps
                item.sets[index].beforeReduction?.reps = reps
                item.sets[index].beforeReduction?.suggestedReps = reps
            }
        }
        item.stagnationHandled = true
        exercises[exerciseIndex] = item
        if item.stagnationResetWeight != nil {
            refreshPlannedWarmUps(exerciseIndex: exerciseIndex, keepsEdited: true, store: store)
        }
    }

    func applyAllBreakWeights(store: GymStore) {
        for index in exercises.indices where exercises[index].openBreakWeight != nil {
            applyStagnationReset(exerciseIndex: index, store: store)
        }
        showsBreakNotice = false
    }

    func keepAllWeightsAfterBreak() {
        for index in exercises.indices where exercises[index].openBreakWeight != nil {
            dismissStagnation(exerciseIndex: index)
        }
        showsBreakNotice = false
    }

    func dismissStagnation(exerciseIndex: Int) {
        guard exercises.indices.contains(exerciseIndex) else { return }
        exercises[exerciseIndex].stagnationHandled = true
    }

    /// Switches to `variant`. A variant of another gym is assigned to the gym of this workout by `saveSession`.
    func useVariant(
        _ variant: Variant,
        forExerciseAt index: Int,
        includesLoggedSets: Bool,
        store: GymStore
    ) {
        if includesLoggedSets {
            refreshVariant(variant, forExerciseAt: index, store: store)
        } else {
            continueWithVariant(variant, forExerciseAt: index, store: store)
        }
    }

    /// Variants the exercise can switch to in the gym of this workout. Without a gym these are all of them.
    func variantsInGym(forExerciseAt index: Int, store: GymStore) -> [Variant] {
        guard exercises.indices.contains(index) else { return [] }
        let item = exercises[index]
        return VariantResolver.matchingVariants(
            for: item.exerciseId,
            in: gymId,
            from: store.snapshot.variants
        )
        .filter { $0.id != item.variantId }
    }

    /// Variants the exercise can switch to that are not available in the gym of this workout yet.
    func variantsFromOtherGyms(forExerciseAt index: Int, store: GymStore) -> [Variant] {
        guard let gymId, exercises.indices.contains(index) else { return [] }
        let item = exercises[index]
        return VariantResolver.adoptableVariants(
            for: item.exerciseId,
            forGym: gymId,
            from: store.snapshot.variants
        )
        .filter { $0.id != item.variantId }
    }

    func addExercise(exerciseId: UUID, variantId: UUID? = nil, store: GymStore) {
        let preferred = VariantResolver.preferredVariant(
            for: exerciseId,
            in: gymId,
            trainingDayId: trainingDayId,
            from: store.snapshot.variants,
            sessions: store.snapshot.sessions
        )
        let variant =
            variantId.flatMap { id in store.snapshot.variants.first(where: { $0.id == id }) }
            ?? preferred
        let item = Self.populateItem(
            exerciseId: exerciseId,
            variant: variant,
            repRange: .hypertrophy,
            plannedSets: 3,
            restSeconds: store.snapshot.exercises.defaultRestSeconds(of: exerciseId),
            supersetGroup: nil,
            note: nil,
            isPlanned: false,
            gymId: gymId,
            trainingDayId: trainingDayId,
            store: store
        )
        exercises.append(item)
        selectedExerciseIndex = exercises.count - 1
    }

    /// Replaces an exercise for this session. Sets already logged stay, and the new exercise takes over the open ones.
    func substituteExercise(at index: Int, with newExerciseId: UUID, store: GymStore) {
        guard exercises.indices.contains(index) else { return }
        let current = exercises[index]
        let loggedWorkingCount = current.sets.filter { $0.isCompleted && $0.type == .working }.count
        let newItem = Self.buildExerciseItem(
            exerciseId: newExerciseId,
            repRange: current.repRange,
            plannedSets: max(1, current.plannedSets - loggedWorkingCount),
            restSeconds: RestDuration.resolve(
                sessionOverride: current.restOverride,
                exerciseDefault: store.snapshot.exercises.defaultRestSeconds(of: newExerciseId)
            ),
            supersetGroup: current.supersetGroup,
            note: hasLoggedSets(exerciseIndex: index) ? nil : current.note,
            isPlanned: current.isPlanned,
            gymId: gymId,
            trainingDayId: trainingDayId,
            store: store
        )
        replaceOpenSets(ofExerciseAt: index, with: newItem, store: store)
    }

    /// Without logged sets the new item takes the place of the exercise, otherwise it follows the logged ones.
    private func replaceOpenSets(
        ofExerciseAt index: Int,
        with newItem: ActiveExerciseItem,
        store: GymStore
    ) {
        var newItem = newItem
        newItem.planIndex = exercises[index].planIndex
        newItem.restOverride = exercises[index].restOverride
        Self.addPlannedWarmUps(
            exercises[index].openPlannedWarmUpCount,
            to: &newItem,
            gymId: gymId,
            store: store
        )
        if continuedExerciseId == exercises[index].id { continuedExerciseId = newItem.id }
        let logged = exercises[index].sets.filter(\.isCompleted)
        guard !logged.isEmpty else {
            exercises[index] = newItem
            return
        }
        exercises[index].sets = logged
        exercises[index].plannedSets = logged.filter { $0.type == .working }.count
        exercises[index].supersetGroup = nil
        exercises.insert(newItem, at: index + 1)
        if selectedExerciseIndex >= index {
            selectedExerciseIndex += 1
        }
    }

    /// Skips only the open sets of an exercise. Skipping the current one moves on to the next open exercise.
    func toggleSkip(exerciseIndex: Int) {
        guard exercises.indices.contains(exerciseIndex) else { return }
        exercises[exerciseIndex].isSkipped.toggle()
        if exercises[exerciseIndex].isSkipped, exerciseIndex == selectedExerciseIndex,
            let next = nextOpenExerciseIndex(after: exerciseIndex)
        {
            selectedExerciseIndex = next
        }
    }

    /// Drag and drop in a list; `destination` is the offset before the dragged exercise is taken out.
    func moveExercises(from source: IndexSet, to destination: Int) {
        guard let index = source.first else { return }
        moveExercise(from: index, to: destination > index ? destination - 1 : destination)
    }

    /// Moves only this exercise; a superset with another exercise in between dissolves. Keeps the selection.
    func moveExercise(from sourceIndex: Int, to targetIndex: Int) {
        keepingSelection { $0.moveExercise(from: sourceIndex, to: targetIndex) }
    }

    private func keepingSelection(_ change: (inout [ActiveExerciseItem]) -> Void) {
        let selectedId = currentExercise?.id
        change(&exercises)
        if let selectedId, let index = exercises.firstIndex(where: { $0.id == selectedId }) {
            selectedExerciseIndex = index
        }
    }

    // MARK: - Live Activity snapshot & direct check-off

    /// The next open set in the order of the workout, starting with the exercise that is being continued.
    private func activeLiveActivityTarget() -> (exerciseIndex: Int, setIndex: Int)? {
        let start = exercises.firstIndex { $0.id == continuedExerciseId } ?? 0
        let order = exercises.indices.map { (start + $0) % exercises.count }
            .filter { !exercises[$0].isSkipped && exercises[$0].nextUnloggedSetIndex != nil }
        // Warm-ups that were left open come last.
        let target =
            order.first { index in
                index == start || exercises[index].lastOpenWorkingSetIndex != nil
            } ?? order.first
        guard let target, let setIndex = exercises[target].nextUnloggedSetIndex else { return nil }
        return (target, setIndex)
    }

    func currentLiveActivitySnapshot(store: GymStore) -> LiveActivityWorkoutSnapshot {
        if exercises.isEmpty {
            return LiveActivityWorkoutSnapshot(
                exerciseName: title,
                setLabel: "",
                targetSummary: String(appLocalized: "Add an exercise in the app"),
                completedSets: 0,
                totalSets: 0,
                canCheckOff: false,
                isWorkoutComplete: false
            )
        }

        guard let target = activeLiveActivityTarget() else {
            return LiveActivityWorkoutSnapshot(
                exerciseName: title,
                setLabel: String(appLocalized: "All sets logged"),
                targetSummary: String(appLocalized: "Open app to finish workout"),
                completedSets: completedWorkingSetCount,
                totalSets: totalWorkingSetCount,
                canCheckOff: false,
                isWorkoutComplete: true
            )
        }

        let item = exercises[target.exerciseIndex]
        let row = item.sets[target.setIndex]
        let exName =
            store.snapshot.exercises.first(where: { $0.id == item.exerciseId })?.name
            ?? String(appLocalized: "Exercise")
        let variant = item.variantId.flatMap { id in
            store.snapshot.variants.first(where: { $0.id == id })
        }
        let kind = variant?.weightKind ?? .absolute

        let hasVariant = variant != nil
        let hasValidWeight = (kind == .bodyweight || row.weight != nil)
        let hasValidReps = ((row.reps ?? 0) > 0)
        let canCheckOff = hasVariant && hasValidWeight && hasValidReps

        let targetSummary: String
        if !hasVariant {
            targetSummary = String(appLocalized: "Assign machine in app")
        } else if kind == .bodyweight, let r = row.reps {
            targetSummary = "\(String(appLocalized: "BW")) × \(r)"
        } else if let w = row.weight, let r = row.reps {
            targetSummary = weightAndReps(w, r, kind: kind, store: store)
        } else if let w = row.weight {
            targetSummary = AppFormatting.formatWeight(
                w,
                kind: kind,
                unit: store.weightUnit(forGym: gymId)
            )
        } else if let r = row.reps {
            targetSummary = String(appLocalized: "\(r) reps · enter weight in app")
        } else {
            targetSummary = String(appLocalized: "Enter weight & reps in app")
        }

        var suggestionSummary: String?
        if hasVariant, kind != .bodyweight, let weight = row.suggestedWeight,
            let reps = row.suggestedReps ?? row.reps
        {
            let summary = weightAndReps(weight, reps, kind: kind, store: store)
            suggestionSummary = summary == targetSummary ? nil : summary
        }

        return LiveActivityWorkoutSnapshot(
            exerciseName: exName,
            variantName: store.variantLabel(id: item.variantId),
            setLabel: setLabel(in: item.sets, at: target.setIndex),
            targetSummary: targetSummary,
            suggestionSummary: suggestionSummary,
            completedSets: completedWorkingSetCount,
            totalSets: totalWorkingSetCount,
            canCheckOff: canCheckOff,
            isWorkoutComplete: false
        )
    }

    @discardableResult
    func checkOffCurrentSetFromLiveActivity(store: GymStore) -> Bool {
        guard let target = activeLiveActivityTarget() else { return false }
        let snapshot = currentLiveActivitySnapshot(store: store)
        guard snapshot.canCheckOff else { return false }
        if selectedExerciseIndex != target.exerciseIndex {
            selectedExerciseIndex = target.exerciseIndex
        }
        toggleCheckOff(exerciseIndex: target.exerciseIndex, setIndex: target.setIndex, store: store)
        return true
    }

    /// Logs the next set with the suggested instead of the entered values, if the Live Activity offers that.
    @discardableResult
    func useSuggestionFromLiveActivity(store: GymStore) -> Bool {
        guard let target = activeLiveActivityTarget(),
            currentLiveActivitySnapshot(store: store).suggestionSummary != nil
        else { return false }
        if selectedExerciseIndex != target.exerciseIndex {
            selectedExerciseIndex = target.exerciseIndex
        }
        let row = exercises[target.exerciseIndex].sets[target.setIndex]
        updateSet(
            exerciseIndex: target.exerciseIndex,
            setIndex: target.setIndex,
            weight: row.suggestedWeight,
            reps: row.suggestedReps ?? row.reps,
            rir: row.rir,
            confirmCheckOff: true,
            store: store
        )
        return true
    }

    private func weightAndReps(_ weight: Double, _ reps: Int, kind: WeightKind, store: GymStore)
        -> String
    {
        "\(AppFormatting.formatWeight(weight, kind: kind, unit: store.weightUnit(forGym: gymId))) × \(reps)"
    }

    // MARK: - Persistence

    func buildSession() -> WorkoutSession {
        let elapsed = max(0, Int(now().timeIntervalSince(startedAt)))
        let sessionExercises: [SessionExercise] =
            exercises
            .compactMap { item in
                guard let variantId = item.variantId else { return nil }
                let completedSets = item.sets
                    .filter(\.isCompleted)
                    .map { row in
                        WorkoutSet(
                            type: row.type,
                            weight: row.weight,
                            reps: row.reps,
                            rir: row.rir
                        )
                    }
                guard !completedSets.isEmpty else { return nil }
                return SessionExercise(
                    variantId: variantId,
                    supersetGroup: item.supersetGroup,
                    note: item.note,
                    sets: completedSets
                )
            }

        return WorkoutSession(
            id: sessionId,
            planVersionId: planVersionId,
            trainingDayId: trainingDayId,
            gymId: gymId,
            name: plannedWorkoutId == nil ? nil : title,
            startedAt: startedAt,
            durationSeconds: elapsed,
            exercises: sessionExercises
        )
    }

    /// Exercises as the user left them, to compare them with the plan. Empty when a draft of an older app version does
    /// not say where the exercises come from.
    func workoutLayout() -> [WorkoutLayoutEntry] {
        guard !exercises.contains(where: { $0.isPlanned && $0.planIndex == nil }) else { return [] }
        return exercises.map { item in
            let workingSets = item.sets.filter { $0.type == .working }
            return WorkoutLayoutEntry(
                planIndex: item.planIndex,
                exerciseId: item.exerciseId,
                workingSets: workingSets.count,
                hasLoggedWorkingSet: workingSets.contains(where: \.isCompleted),
                repRange: item.repRange,
                supersetGroup: item.supersetGroup
            )
        }
    }

    /// Returns the stored session, or nil when saving failed and the workout must stay active.
    /// Only now the variants it was done with become available in its gym, so that one that was only tried out or
    /// chosen by mistake leaves no trace.
    func saveSession(to store: GymStore) -> WorkoutSession? {
        let session = buildSession()
        store.saveSession(
            session,
            layout: workoutLayout(),
            completing: plannedWorkoutId
        )
        guard let saved = store.snapshot.sessions.first(where: { $0.id == session.id }) else {
            return nil
        }
        if let gymId {
            for exercise in saved.exercises {
                store.adoptVariant(exercise.variantId, forGym: gymId)
            }
        }
        return saved
    }

    func makeDraft(restTimerState: RestTimerState) -> ActiveWorkoutDraft {
        ActiveWorkoutDraft(
            sessionId: sessionId,
            title: title,
            planVersionId: planVersionId,
            trainingDayId: trainingDayId,
            gymId: gymId,
            startedAt: startedAt,
            selectedExerciseIndex: selectedExerciseIndex,
            exercises: exercises,
            restTimerState: restTimerState,
            continuedExerciseId: continuedExerciseId,
            plannedWorkoutId: plannedWorkoutId
        )
    }

    static func restore(
        from draft: ActiveWorkoutDraft,
        now: @escaping @Sendable () -> Date
    ) -> ActiveWorkoutViewModel {
        let vm = ActiveWorkoutViewModel(
            sessionId: draft.sessionId,
            title: draft.title,
            planVersionId: draft.planVersionId,
            trainingDayId: draft.trainingDayId,
            plannedWorkoutId: draft.plannedWorkoutId,
            gymId: draft.gymId,
            startedAt: draft.startedAt,
            exercises: draft.exercises,
            now: now
        )
        if draft.exercises.indices.contains(draft.selectedExerciseIndex) {
            vm.selectedExerciseIndex = draft.selectedExerciseIndex
        } else {
            vm.selectedExerciseIndex = 0
        }
        vm.continuedExerciseId = draft.continuedExerciseId
        return vm
    }
}
