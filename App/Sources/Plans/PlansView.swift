import GymCore
import SwiftUI

/// Plans tab displaying the active plan, days/exercises, plan switcher, editor, version history, and AI exchange.
struct PlansView: View {
    @Environment(GymStore.self) private var store
    @Binding var openCreatePlanTrigger: Bool
    @State private var showCreatePlan = false
    @State private var showEditPlan = false
    @State private var showAIExchange = false
    @State private var planToDelete: Plan?

    init(openCreatePlanTrigger: Binding<Bool> = .constant(false)) {
        _openCreatePlanTrigger = openCreatePlanTrigger
    }

    private var activePlan: Plan? {
        store.activePlan
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.snapshot.plans.isEmpty {
                    ContentUnavailableView {
                        Label(String(appLocalized: "No training plans yet"), systemImage: "list.clipboard")
                    } description: {
                        Text(String(appLocalized: "Create a rotating plan or paste a validated proposal from an AI assistant."))
                    } actions: {
                        Button(String(appLocalized: "Create a plan")) {
                            showCreatePlan = true
                        }
                        .buttonStyle(.borderedProminent)
                        Button(String(appLocalized: "Create with AI")) {
                            showAIExchange = true
                        }
                        .buttonStyle(.bordered)
                    }
                } else if let plan = activePlan {
                    planContent(plan: plan)
                }
            }
            .navigationTitle(String(appLocalized: "Plans"))
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button {
                            showCreatePlan = true
                        } label: {
                            Label(String(appLocalized: "New plan"), systemImage: "plus")
                        }
                        if let plan = activePlan {
                            Button {
                                showEditPlan = true
                            } label: {
                                Label(String(appLocalized: "Edit plan"), systemImage: "pencil")
                            }
                            Divider()
                            Button(role: .destructive) {
                                planToDelete = plan
                            } label: {
                                Label(String(appLocalized: "Delete plan"), systemImage: "trash")
                            }
                        }
                    } label: {
                        Label(String(appLocalized: "Actions"), systemImage: "ellipsis.circle")
                    }
                }
            }
            .sheet(isPresented: $showCreatePlan) {
                PlanEditorView(existingPlan: nil)
            }
            .sheet(isPresented: $showEditPlan) {
                if let plan = activePlan {
                    PlanEditorView(existingPlan: plan)
                }
            }
            .sheet(isPresented: $showAIExchange) {
                AIExchangeSheet(activePlan: activePlan)
            }
            .confirmationDialog(
                String(appLocalized: "Delete this plan?"),
                isPresented: Binding(
                    get: { planToDelete != nil },
                    set: { if !$0 { planToDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button(String(appLocalized: "Delete plan"), role: .destructive) {
                    if let target = planToDelete {
                        store.deletePlan(id: target.id)
                    }
                    planToDelete = nil
                }
                Button(String(appLocalized: "Cancel"), role: .cancel) {
                    planToDelete = nil
                }
            } message: {
                Text(String(appLocalized: "Logged workouts and exercises stay intact."))
            }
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
                Section(String(appLocalized: "Active plan")) {
                    Picker(
                        String(appLocalized: "Plan"),
                        selection: Binding(
                            get: { plan.id },
                            set: { store.setActivePlan($0) }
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
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(plan.name)
                            .font(.headline)
                        Text(
                            String(
                                appLocalized: "Version \(plan.versions.count) · \(AppFormatting.formatDate(version.createdAt, date: .abbreviated, time: .omitted))"
                            )
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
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

                    NavigationLink {
                        PlanVersionHistoryView(plan: plan)
                    } label: {
                        Label(
                            String(appLocalized: "Version history (\(plan.versions.count))"),
                            systemImage: "clock.arrow.circlepath"
                        )
                    }

                    Button {
                        showAIExchange = true
                    } label: {
                        Label(String(appLocalized: "Adapt with AI"), systemImage: "sparkles")
                    }
                }

                ForEach(version.days) { day in
                    Section {
                        if day.exercises.isEmpty {
                            Text(String(appLocalized: "No exercises in this day."))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        } else {
                            let labels = day.exercises.supersetLabels
                            ForEach(Array(day.exercises.enumerated()), id: \.offset) { idx, ex in
                                let name = store.snapshot.exercises.first { $0.id == ex.exerciseId }?.name
                                    ?? String(appLocalized: "Exercise")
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
                                                .accessibilityLabel(String(appLocalized: "Superset"))
                                        }
                                    }
                                    .padding(.vertical, 2)
                                }
                            }
                        }
                    } header: {
                        dayHeader(day, cycle: cycle)
                    }
                }
            }
        }
    }

    private func planOptionTitle(_ plan: Plan) -> String {
        guard let cycle = store.cycleStatus(of: plan) else { return plan.name }
        return "\(plan.name) · \(String(appLocalized: "Cycle \(cycle.number)"))"
    }

    private func dayHeader(_ day: TrainingDay, cycle: PlanCycleStatus?) -> some View {
        HStack {
            Text(day.name)
            Spacer()
            if let cycle {
                if cycle.trainedDayIds.contains(day.id) {
                    Label(String(appLocalized: "Done"), systemImage: "checkmark.circle.fill")
                } else if cycle.skippedDayIds.contains(day.id) {
                    Label(String(appLocalized: "Skipped"), systemImage: "forward.end.fill")
                } else if cycle.nextDay.id == day.id {
                    Label(String(appLocalized: "Next"), systemImage: "arrow.right.circle")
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
        Text(String(appLocalized: "Planned duration completed. You can keep going or switch plans."))
            .font(.subheadline)
            .foregroundStyle(.primary)
    }
}

#Preview {
    PlansView()
        .environment(GymStore.makePreviewStore(populated: true))
}
