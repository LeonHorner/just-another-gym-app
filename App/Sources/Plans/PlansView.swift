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
                        Label(String(localized: "No training plans yet"), systemImage: "list.clipboard")
                    } description: {
                        Text(String(localized: "Create a rotating plan or paste a validated proposal from an AI assistant."))
                    } actions: {
                        Button(String(localized: "Create a plan")) {
                            showCreatePlan = true
                        }
                        .buttonStyle(.borderedProminent)
                        Button(String(localized: "AI plan exchange")) {
                            showAIExchange = true
                        }
                        .buttonStyle(.bordered)
                    }
                } else if let plan = activePlan {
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
                        if let plan = activePlan {
                            Button {
                                showEditPlan = true
                            } label: {
                                Label(String(localized: "Edit active plan"), systemImage: "pencil")
                            }
                            Divider()
                            Button(role: .destructive) {
                                planToDelete = plan
                            } label: {
                                Label(String(localized: "Delete plan"), systemImage: "trash")
                            }
                        }
                        Divider()
                        Button {
                            showAIExchange = true
                        } label: {
                            Label(String(localized: "AI plan exchange"), systemImage: "sparkles")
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
                if let plan = activePlan {
                    PlanEditorView(existingPlan: plan)
                }
            }
            .sheet(isPresented: $showAIExchange) {
                AIExchangeSheet(activePlan: activePlan)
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
                Section(String(localized: "Active plan")) {
                    Picker(
                        String(localized: "Plan"),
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
                                localized: "Version \(plan.versions.count) · \(version.createdAt.formatted(date: .abbreviated, time: .omitted))"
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

                    Button {
                        showEditPlan = true
                    } label: {
                        Label(String(localized: "Edit plan (creates new version)"), systemImage: "pencil")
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
                        Label(String(localized: "Export for AI / Import proposal"), systemImage: "sparkles")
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
                        dayHeader(day, cycle: cycle)
                    }
                }
            }
        }
    }

    private func planOptionTitle(_ plan: Plan) -> String {
        guard let cycle = store.cycleStatus(of: plan) else { return plan.name }
        return "\(plan.name) · \(String(localized: "Cycle \(cycle.number)"))"
    }

    private func dayHeader(_ day: TrainingDay, cycle: PlanCycleStatus?) -> some View {
        HStack {
            Text(day.name)
            Spacer()
            if let cycle {
                if cycle.trainedDayIds.contains(day.id) {
                    Label(String(localized: "Done"), systemImage: "checkmark.circle.fill")
                } else if cycle.skippedDayIds.contains(day.id) {
                    Label(String(localized: "Skipped"), systemImage: "forward.end.fill")
                } else if cycle.nextDay.id == day.id {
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
