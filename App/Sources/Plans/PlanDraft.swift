import Foundation
import GymCore

/// Input of the plan editor. Nothing is stored until the draft is turned into a plan version.
struct PlanDraft: Equatable {
    /// Offered until the days change again, so that undoing never overwrites later edits.
    private struct Removal: Equatable {
        let before: [TrainingDay]
        let after: [TrainingDay]
        let removedDay: Bool
    }

    var name: String
    var reason = ""
    var days: [TrainingDay]
    /// Planned number of cycles; nil for a plan without an end.
    var durationCycles: Int?
    private var removal: Removal?

    init(plan: Plan?, firstDayName: String) {
        name = plan?.name ?? ""
        let planDays = plan?.latestVersion?.days ?? []
        days = planDays.isEmpty ? [TrainingDay(name: firstDayName)] : planDays
        // Linked exercises are edited as neighbors, also in plans that stored them apart.
        for index in days.indices {
            days[index].exercises.gatherSupersets()
        }
        durationCycles = plan?.durationCycles
    }

    /// Draft with a single unnamed day, which holds the exercises of a planned single workout.
    init(exercises: [PlanExercise]) {
        name = ""
        days = [TrainingDay(name: "", exercises: exercises)]
        days[0].exercises.gatherSupersets()
    }

    var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !days.isEmpty
    }

    func hasChanges(from original: PlanDraft) -> Bool {
        needsNewVersion(comparedTo: original) || durationCycles != original.durationCycles
    }

    /// The duration belongs to the plan itself, so changing only that keeps the current version.
    func needsNewVersion(comparedTo original: PlanDraft) -> Bool {
        name != original.name || reason != original.reason || days != original.days
    }

    // MARK: - Days and exercises

    /// An empty name keeps the current one.
    mutating func renameDay(id: UUID, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let index = days.firstIndex(where: { $0.id == id }) else { return }
        days[index].name = name
    }

    /// Adds the exercise with common targets and returns its key, because these usually need to be adjusted.
    mutating func addExercise(_ exerciseId: UUID, toDay dayIndex: Int) -> PlanEditorExerciseKey {
        days[dayIndex].exercises.append(
            PlanExercise(exerciseId: exerciseId, sets: 3, repRange: .hypertrophy)
        )
        return PlanEditorExerciseKey(
            day: days[dayIndex],
            index: days[dayIndex].exercises.count - 1
        )
    }

    mutating func moveDay(at index: Int, by offset: Int) {
        guard days.indices.contains(index), days.indices.contains(index + offset) else { return }
        days.swapAt(index, index + offset)
    }

    mutating func removeDay(at index: Int) {
        guard days.indices.contains(index) else { return }
        remove(day: true) { $0.remove(at: index) }
    }

    mutating func removeExercises(at offsets: IndexSet, fromDay dayIndex: Int) {
        guard days.indices.contains(dayIndex) else { return }
        remove(day: false) { days in
            for index in offsets.sorted(by: >) {
                days[dayIndex].exercises.removeSupersetMember(at: index)
            }
        }
    }

    mutating func moveExercise(at index: Int, later: Bool, inDay dayIndex: Int) {
        guard days.indices.contains(dayIndex),
            let target = days[dayIndex].exercises.stepTarget(from: index, later: later)
        else { return }
        days[dayIndex].exercises.moveExercise(from: index, to: target)
    }

    /// Drag and drop in a list; `destination` is the offset before the dragged exercise is taken out.
    mutating func moveExercise(from offsets: IndexSet, to destination: Int, inDay dayIndex: Int) {
        guard days.indices.contains(dayIndex), let source = offsets.first else { return }
        let target = destination > source ? destination - 1 : destination
        days[dayIndex].exercises.moveExercise(from: source, to: target)
    }

    /// Links the exercise with the next one of the day, or separates them if they are linked.
    mutating func toggleSupersetWithNext(at index: Int, inDay dayIndex: Int) {
        guard days.indices.contains(dayIndex) else { return }
        if days[dayIndex].exercises.isLinkedToNext(index) {
            days[dayIndex].exercises.splitSuperset(after: index)
        } else {
            days[dayIndex].exercises.linkSuperset(index, with: index + 1)
        }
    }

    private mutating func remove(day: Bool, _ change: (inout [TrainingDay]) -> Void) {
        let before = days
        change(&days)
        removal = Removal(before: before, after: days, removedDay: day)
    }

    // MARK: - Undo

    var canUndoRemoval: Bool { removal?.after == days }

    var removedDay: Bool { removal?.removedDay == true }

    mutating func undoRemoval() {
        guard let removal, canUndoRemoval else { return }
        days = removal.before
        self.removal = nil
    }

    mutating func dismissUndo() {
        removal = nil
    }

    // MARK: - Saving

    /// `dayFallback` names days whose name was left empty.
    func version(createdAt: Date, reasonFallback: String, dayFallback: (Int) -> String)
        -> PlanVersion
    {
        let trimmedReason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        return PlanVersion(
            createdAt: createdAt,
            reason: trimmedReason.isEmpty ? reasonFallback : trimmedReason,
            days: days.enumerated().map { index, day in
                var named = day
                named.name = day.name.trimmingCharacters(in: .whitespacesAndNewlines)
                if named.name.isEmpty {
                    named.name = dayFallback(index)
                }
                return named
            }
        )
    }
}
