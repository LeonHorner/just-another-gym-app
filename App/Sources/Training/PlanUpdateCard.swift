import GymCore
import SwiftUI

/// Offers to take over the changes of the workout, and confirms it once the plan has them.
struct PlanUpdateCard: View {
    @Environment(GymStore.self) private var store
    let update: PlanUpdate
    let workoutDate: Date

    @State private var isConfirming = false

    private var plan: Plan? { store.snapshot.plans.first { $0.id == update.planId } }

    private var changeTexts: [String] {
        update.changes.map { AppFormatting.planChangeText($0, exercises: store.snapshot.exercises) }
    }

    var body: some View {
        if let plan {
            Group {
                if update.isOpen(in: plan) {
                    offer
                } else {
                    Label(
                        String(appLocalized: "Plan updated"),
                        systemImage: "checkmark.circle.fill"
                    )
                    .font(.body.weight(.semibold))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .solidCardStyle()
        }
    }

    private var offer: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(String(appLocalized: "Your workout differs from the plan"))
                    .font(.body.weight(.semibold))
                Text(overview)
                    .font(.subheadline)
                    .foregroundStyle(.secondaryText)
            }
            .accessibilityElement(children: .combine)
            Button {
                isConfirming = true
            } label: {
                Text(String(appLocalized: "Update plan"))
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.bordered)
            .tint(.accentColor)
        }
        .alert(String(appLocalized: "Update plan?"), isPresented: $isConfirming) {
            Button(String(appLocalized: "Update plan"), action: apply)
                .keyboardShortcut(.defaultAction)
            Button(String(appLocalized: "Cancel"), role: .cancel) {}
        } message: {
            let changes = changeTexts.map { "• \($0)" }.joined(separator: "\n")
            Text(
                String(
                    appLocalized:
                        "From now on, “\(update.day.name)” changes like this:\n\n\(changes)\n\nPast workouts stay as they are."
                )
            )
        }
    }

    private var overview: String {
        let first = changeTexts.first ?? ""
        switch update.changes.count - 1 {
        case ...0: return first
        case 1: return String(appLocalized: "\(first) and 1 more change")
        case let more: return String(appLocalized: "\(first) and \(more) more changes")
        }
    }

    private func apply() {
        let date = AppFormatting.formatDate(workoutDate, date: .abbreviated, time: .omitted)
        store.applyPlanUpdate(
            update,
            reason: String(appLocalized: "Updated after the workout on \(date)")
        )
    }
}

extension AppFormatting {
    /// Describes one change in the words of the plan, for example "Squat: 4 instead of 3 sets".
    static func planChangeText(_ change: PlanChange, exercises: [Exercise]) -> String {
        func name(_ id: UUID) -> String {
            exercises.first { $0.id == id }?.name ?? String(appLocalized: "Exercise")
        }
        switch change {
        case .substituted(let old, let new):
            return String(appLocalized: "\(name(new)) replaces \(name(old))")
        case .workingSets(let exercise, let old, let new):
            return old == 1
                ? String(appLocalized: "\(name(exercise)): \(new) instead of 1 set")
                : String(appLocalized: "\(name(exercise)): \(new) instead of \(old) sets")
        case .added(let exercise):
            return exercise.sets == 1
                ? String(appLocalized: "\(name(exercise.exerciseId)) added with 1 set")
                : String(
                    appLocalized: "\(name(exercise.exerciseId)) added with \(exercise.sets) sets"
                )
        case .removed(let exercise):
            return String(appLocalized: "\(name(exercise)) removed")
        case .order(let exerciseIds):
            return String(
                appLocalized: "New order: \(exerciseIds.map(name).joined(separator: ", "))"
            )
        case .supersets(let groups) where groups.isEmpty:
            return String(appLocalized: "Supersets split")
        case .supersets(let groups):
            let supersets = groups.map { $0.map(name).joined(separator: " + ") }.joined(
                separator: ", "
            )
            return String(appLocalized: "Supersets: \(supersets)")
        }
    }
}
