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
        durationCycles = plan?.durationCycles
    }

    var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !days.isEmpty
    }

    func hasChanges(from original: PlanDraft) -> Bool {
        name != original.name || reason != original.reason || days != original.days
            || durationCycles != original.durationCycles
    }

    // MARK: - Days and exercises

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
        remove(day: false) { $0[dayIndex].exercises.remove(atOffsets: offsets) }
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
    func version(createdAt: Date, reasonFallback: String, dayFallback: (Int) -> String) -> PlanVersion {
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
