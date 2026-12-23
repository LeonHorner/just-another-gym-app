import GymCore
import SwiftUI

/// Plans tab with one plan at a time, at first the active one: days and exercises, editor, version history and
/// AI exchange. Showing another plan does not activate it.
struct PlansView: View {
    @Environment(GymStore.self) private var store
    @Binding var openCreatePlanTrigger: Bool
    @State private var showCreatePlan = false
    @State private var showEditPlan = false
    @State private var showAIExchange = false
    @State private var planToDelete: Plan?
    /// Plan the user looks at instead of the active one.
    @State private var chosenPlanId: UUID?

    init(openCreatePlanTrigger: Binding<Bool> = .constant(false)) {
        _openCreatePlanTrigger = openCreatePlanTrigger
    }

    private var shownPlan: Plan? {
        store.snapshot.plans.first { $0.id == chosenPlanId } ?? store.activePlan
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.snapshot.plans.isEmpty {
                    ContentUnavailableView {
                        Label(String(localized: "No training plans yet"), systemImage: "list.clipboard")
                    } description: {
                        Text(String(localized: "Create a rotating plan or paste a validated proposal from an AI assistant."))
                    } actions: {
                        Button(String(localized: "Create a plan")) {
                            showCreatePlan = true
                        }
                        .buttonStyle(.borderedProminent)
                        Button(String(localized: "Create with AI")) {
                            showAIExchange = true
                        }
                        .buttonStyle(.bordered)
                    }
                } else if let plan = shownPlan {
                    planContent(plan: plan)
                }
            }
            .navigationTitle(String(localized: "Plans"))
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button {
                            showCreatePlan = true
                        } label: {
                            Label(String(localized: "New plan"), systemImage: "plus")
                        }
                        if let plan = shownPlan {
                            Button {
                                showEditPlan = true
                            } label: {
                                Label(String(localized: "Edit plan"), systemImage: "pencil")
                            }
                            Divider()
                            Button(role: .destructive) {
                                planToDelete = plan
                            } label: {
                                Label(String(localized: "Delete plan"), systemImage: "trash")
                            }
                        }
                    } label: {
                        Label(String(localized: "Actions"), systemImage: "ellipsis.circle")
                    }
                }
            }
            .sheet(isPresented: $showCreatePlan) {
                PlanEditorView(existingPlan: nil)
            }
            .sheet(isPresented: $showEditPlan) {
                if let plan = shownPlan {
                    PlanEditorView(existingPlan: plan)
                }
            }
            .sheet(isPresented: $showAIExchange) {
                AIExchangeSheet(plan: shownPlan)
            }
            .confirmationDialog(
                String(localized: "Delete this plan?"),
                isPresented: Binding(
                    get: { planToDelete != nil },
                    set: { if !$0 { planToDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button(String(localized: "Delete plan"), role: .destructive) {
                    if let target = planToDelete {
                        store.deletePlan(id: target.id)
                    }
                    planToDelete = nil
                }
                Button(String(localized: "Cancel"), role: .cancel) {
                    planToDelete = nil
                }
            } message: {
                Text(String(localized: "Logged workouts and exercises stay intact."))
            }
            // A plan that was just created or activated is the one to look at.
            .onChange(of: store.activePlan?.id) { chosenPlanId = nil }
            .onAppear {
                if openCreatePlanTrigger {
                    showCreatePlan = true
                    openCreatePlanTrigger = false
                }
            }
            .onChange(of: openCreatePlanTrigger) { _, newValue in
                if newValue {
                    showCreatePlan = true
                    openCreatePlanTrigger = false
                }
            }
        }
    }

    private func planContent(plan: Plan) -> some View {
        List {
            if store.snapshot.plans.count > 1 {
                Section {
                    Picker(
                        String(localized: "Plan"),
                        selection: Binding(
                            get: { plan.id },
                            set: { chosenPlanId = $0 }
                        )
                    ) {
                        ForEach(store.snapshot.plans) { item in
                            Text(planOptionTitle(item)).tag(item.id)
                        }
                    }
                }
            }

            if let version = plan.latestVersion {
                let cycle = store.cycleStatus(of: plan)
                let isActive = plan.id == store.activePlan?.id
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(plan.name)
                            .font(.headline)
                        Text(
                            String(
                                localized: "Version \(plan.versions.count) · \(version.createdAt.formatted(date: .abbreviated, time: .omitted))"
                            )
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        // A single plan is always the active one, so there is nothing to tell apart.
                        if isActive && store.snapshot.plans.count > 1 {
                            Label(String(localized: "Active plan"), systemImage: "checkmark.circle.fill")
                                .font(.subheadline)
                                .foregroundStyle(.tint)
                        }
                        if let cycle {
                            Label(
                                AppFormatting.formatCycle(cycle),
                                systemImage: "arrow.trianglehead.2.clockwise.rotate.90"
                            )
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            if cycle.isDurationCompleted {
                                PlanDurationCompletedText()
                            }
                        }
                        if let reason = version.reason, !reason.isEmpty {
                            Text(reason)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)

                    if !isActive {
                        Button {
                            store.setActivePlan(plan.id)
                        } label: {
                            Label(String(localized: "Use as active plan"), systemImage: "checkmark.circle")
                        }
                    }

                    NavigationLink {
                        PlanVersionHistoryView(plan: plan)
                    } label: {
                        Label(
                            String(localized: "Version history (\(plan.versions.count))"),
                            systemImage: "clock.arrow.circlepath"
                        )
                    }

                    Button {
                        showAIExchange = true
                    } label: {
                        Label(String(localized: "Adapt with AI"), systemImage: "sparkles")
                    }
                }

                ForEach(version.days) { day in
                    Section {
                        if day.exercises.isEmpty {
                            Text(String(localized: "No exercises in this day."))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        } else {
                            let labels = day.exercises.supersetLabels
                            ForEach(Array(day.exercises.enumerated()), id: \.offset) { idx, ex in
                                let name = store.snapshot.exercises.first { $0.id == ex.exerciseId }?.name
                                    ?? String(localized: "Exercise")
                                NavigationLink {
                                    ExerciseDetailView(exerciseId: ex.exerciseId)
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text("\(labels[idx]). \(name)")
                                                .font(.body.weight(.medium))
                                            Text(exerciseSubtitle(ex))
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        if labels[idx].last?.isLetter == true {
                                            Image(systemName: "link")
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(.tint)
                                                .accessibilityLabel(String(localized: "Superset"))
                                        }
                                    }
                                    .padding(.vertical, 2)
                                }
                            }
                        }
                    } header: {
                        dayHeader(day, cycle: cycle, isActive: isActive)
                    }
                }
            }
        }
    }

    private func planOptionTitle(_ plan: Plan) -> String {
        plan.id == store.activePlan?.id ? "\(plan.name) · \(String(localized: "Active"))" : plan.name
    }

    private func dayHeader(_ day: TrainingDay, cycle: PlanCycleStatus?, isActive: Bool) -> some View {
        HStack {
            Text(day.name)
            Spacer()
            if let cycle {
                if cycle.trainedDayIds.contains(day.id) {
                    Label(String(localized: "Done"), systemImage: "checkmark.circle.fill")
                } else if cycle.skippedDayIds.contains(day.id) {
                    Label(String(localized: "Skipped"), systemImage: "forward.end.fill")
                } else if isActive && cycle.nextDay.id == day.id {
                    Label(String(localized: "Next"), systemImage: "arrow.right.circle")
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func exerciseSubtitle(_ ex: PlanExercise) -> String {
        var parts = ["\(ex.sets)×\(AppFormatting.formatRepRange(ex.repRange))"]
        if let rest = ex.restSeconds {
            parts.append("\(rest) s")
        }
        return parts.joined(separator: " · ")
    }
}

/// Shown once all planned cycles are done. Nothing is blocked, because the user decides what comes next.
struct PlanDurationCompletedText: View {
    var body: some View {
        Text(String(localized: "Planned duration completed. You can keep going or switch plans."))
            .font(.subheadline)
            .foregroundStyle(.primary)
    }
}

#Preview {
    PlansView()
        .environment(GymStore.makePreviewStore(populated: true))
}
