import GymCore
import SwiftUI

/// Offers to take over the changes of the workout, and confirms it once the plan has them.
struct PlanUpdateCard: View {
    @Environment(GymStore.self) private var store
    let update: PlanUpdate
    let onReview: () -> Void

    private var plan: Plan? { store.snapshot.plans.first { $0.id == update.planId } }

    var body: some View {
        if let plan {
            Group {
                if update.isOpen(in: plan) {
                    offer
                } else {
                    Label(String(appLocalized: "Plan updated"), systemImage: "checkmark.circle.fill")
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
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            Button(action: onReview) {
                Text(String(appLocalized: "Update plan"))
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.bordered)
            .tint(.accentColor)
        }
    }

    private var overview: String {
        let first = update.changes.first.map { PlanChangeText($0, store: store).title } ?? ""
        switch update.changes.count - 1 {
        case ...0: return first
        case 1: return String(appLocalized: "\(first) and 1 more change")
        case let more: return String(appLocalized: "\(first) and \(more) more changes")
        }
    }
}

/// Lists the changes of the workout. Only the checked ones become part of a new plan version.
struct PlanUpdateSheet: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let update: PlanUpdate
    let workoutDate: Date

    @State private var selectedIds: Set<Int>

    init(update: PlanUpdate, workoutDate: Date) {
        self.update = update
        self.workoutDate = workoutDate
        _selectedIds = State(initialValue: Set(update.changes.map(\.id)))
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(update.changes) { change in
                        changeRow(change)
                    }
                } header: {
                    Text(
                        String(
                            appLocalized:
                                "What should apply to “\(update.day.name)” from now on? Past workouts stay as they are."
                        )
                    )
                    .font(.subheadline)
                    .textCase(nil)
                    .padding(.bottom, 8)
                }
            }
            .navigationTitle(String(appLocalized: "Update plan"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(appLocalized: "Cancel")) { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(action: apply) {
                    Text(applyLabel)
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!update.changesDay(selectedIds: selectedIds))
                .padding(.horizontal)
                .padding(.vertical, 12)
                .background(.bar)
            }
        }
    }

    private var applyLabel: String {
        selectedIds.count == 1
            ? String(appLocalized: "Apply 1 change")
            : String(appLocalized: "Apply \(selectedIds.count) changes")
    }

    private func changeRow(_ change: PlanChange) -> some View {
        let text = PlanChangeText(change, store: store)
        let isSelected = selectedIds.contains(change.id)
        return Button {
            selectedIds.formSymmetricDifference([change.id])
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(text.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.primary)
                    if let detail = text.detail {
                        Text(detail)
                            .font(.subheadline)
                            .foregroundStyle(Color.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func apply() {
        let date = AppFormatting.formatDate(workoutDate, date: .abbreviated, time: .omitted)
        store.applyPlanUpdate(
            update,
            selectedIds: selectedIds,
            reason: String(appLocalized: "Updated after the workout on \(date)")
        )
        dismiss()
    }
}

/// Describes one change in the words of the plan.
struct PlanChangeText: Equatable {
    let title: String
    var detail: String?

    @MainActor
    init(_ change: PlanChange, store: GymStore) {
        func name(_ id: UUID) -> String {
            store.snapshot.exercises.first { $0.id == id }?.name ?? String(appLocalized: "Exercise")
        }
        switch change.kind {
        case .substituted(let old, let new):
            title = String(appLocalized: "\(name(new)) replaces \(name(old))")
            detail = String(appLocalized: "Reps and rest stay as planned")
        case .workingSets(let exercise, let old, let new):
            title =
                old == 1
                ? String(appLocalized: "\(name(exercise)): \(new) instead of 1 set")
                : String(appLocalized: "\(name(exercise)): \(new) instead of \(old) sets")
        case .added(let exercise):
            title = String(appLocalized: "\(name(exercise.exerciseId)) added")
            let reps = AppFormatting.formatRepRange(exercise.repRange)
            detail =
                exercise.sets == 1
                ? String(appLocalized: "1 set, \(reps) reps")
                : String(appLocalized: "\(exercise.sets) sets, \(reps) reps")
        case .removed(let exercise):
            title = String(appLocalized: "\(name(exercise)) removed")
        case .order(let exercises):
            title = String(appLocalized: "New order")
            detail = exercises.map(name).joined(separator: ", ")
        case .supersets(let groups) where groups.isEmpty:
            title = String(appLocalized: "Supersets split")
        case .supersets(let groups):
            title = String(appLocalized: "Supersets changed")
            detail = groups.map { $0.map(name).joined(separator: " + ") }.joined(separator: "\n")
        }
    }
}
