import GymCore
import SwiftUI

/// Plans tab with the active plan. All other plans are in their own list.
struct PlansView: View {
    @Environment(GymStore.self) private var store
    @Binding var openCreatePlanTrigger: Bool
    @State private var showCreatePlan = false
    @State private var showAIExchange = false

    init(openCreatePlanTrigger: Binding<Bool> = .constant(false)) {
        _openCreatePlanTrigger = openCreatePlanTrigger
    }

    var body: some View {
        NavigationStack {
            Group {
                if let plan = store.activePlan {
                    PlanContentView(plan: plan, isInPlansTab: true)
                } else {
                    ContentUnavailableView {
                        Label(
                            String(appLocalized: "No training plans yet"),
                            systemImage: "list.clipboard"
                        )
                    } description: {
                        Text(
                            String(
                                appLocalized:
                                    "Create a rotating plan or paste a validated proposal from an AI assistant."
                            )
                        )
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
                }
            }
            .navigationTitle(String(appLocalized: "Plans"))
            .toolbar {
                if store.activePlan != nil {
                    ToolbarItemGroup(placement: .primaryAction) {
                        NavigationLink(String(appLocalized: "All plans")) {
                            AllPlansView()
                        }
                        Button {
                            showCreatePlan = true
                        } label: {
                            Label(String(appLocalized: "New plan"), systemImage: "plus")
                        }
                    }
                }
            }
            .sheet(isPresented: $showCreatePlan) {
                PlanEditorView(existingPlan: nil)
            }
            .sheet(isPresented: $showAIExchange) {
                AIExchangeSheet(plan: nil)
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
}

/// Every plan with its days. The active one comes first and is marked.
struct AllPlansView: View {
    @Environment(GymStore.self) private var store
    @State private var showCreatePlan = false

    private var plans: [Plan] {
        let activeId = store.activePlan?.id
        return store.snapshot.plans.filter { $0.id == activeId }
            + store.snapshot.plans.filter { $0.id != activeId }
    }

    var body: some View {
        List {
            ForEach(plans) { plan in
                NavigationLink {
                    PlanDetailView(planId: plan.id)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(plan.name)
                            Text(
                                (plan.latestVersion?.days ?? []).map(\.name).joined(
                                    separator: " · "
                                )
                            )
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                        }
                        Spacer()
                        if plan.id == store.activePlan?.id {
                            Text(String(appLocalized: "Active"))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tint)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Color.accentColor.opacity(0.12), in: Capsule())
                        }
                    }
                }
            }
        }
        .overlay {
            // Only after the last plan was deleted from here.
            if plans.isEmpty {
                ContentUnavailableView(
                    String(appLocalized: "No training plans yet"),
                    systemImage: "list.clipboard"
                )
            }
        }
        .navigationTitle(String(appLocalized: "All plans"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showCreatePlan = true
                } label: {
                    Label(String(appLocalized: "New plan"), systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showCreatePlan) {
            PlanEditorView(existingPlan: nil)
        }
    }
}

/// Page of one plan, active or not. Opening it does not activate the plan.
struct PlanDetailView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let planId: UUID
    @State private var showEditPlan = false
    @State private var showDeleteConfirmation = false

    private var plan: Plan? {
        store.snapshot.plans.first { $0.id == planId }
    }

    var body: some View {
        Group {
            if let plan {
                PlanContentView(plan: plan)
            }
        }
        .navigationTitle(plan?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button {
                        showEditPlan = true
                    } label: {
                        Label(String(appLocalized: "Edit plan"), systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        showDeleteConfirmation = true
                    } label: {
                        Label(String(appLocalized: "Delete plan"), systemImage: "trash")
                    }
                } label: {
                    Label(String(appLocalized: "Actions"), systemImage: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showEditPlan) {
            if let plan {
                PlanEditorView(existingPlan: plan)
            }
        }
        .confirmationDialog(
            String(appLocalized: "Delete this plan?"),
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button(String(appLocalized: "Delete plan"), role: .destructive) {
                store.deletePlan(id: planId)
                dismiss()
            }
            Button(String(appLocalized: "Cancel"), role: .cancel) {}
        } message: {
            Text(String(appLocalized: "Logged workouts and exercises stay intact."))
        }
    }
}

/// Card and days of a plan, the same for the active plan and for every other one. Only the card in the plans tab has
/// buttons to switch and edit the plan; the page of a plan has a menu instead.
private struct PlanContentView: View {
    @Environment(GymStore.self) private var store
    let plan: Plan
    var isInPlansTab = false
    @State private var showEditPlan = false
    @State private var showAIExchange = false

    var body: some View {
        List {
            if let version = plan.latestVersion {
                let cycle = store.cycleStatus(of: plan)
                let isActive = plan.id == store.activePlan?.id
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(plan.name)
                                .font(.headline)
                            Spacer()
                            if isInPlansTab {
                                if store.snapshot.plans.count > 1 {
                                    switchPlanMenu
                                }
                                Button {
                                    showEditPlan = true
                                } label: {
                                    Label(String(appLocalized: "Edit plan"), systemImage: "pencil")
                                        .labelStyle(.iconOnly)
                                        .frame(minWidth: 44, minHeight: 44)
                                        .contentShape(Rectangle())
                                }
                                // Without this the whole row of the list would act as the button.
                                .buttonStyle(.borderless)
                            }
                        }
                        Text(
                            String(
                                appLocalized:
                                    "Version \(plan.versions.count) · \(AppFormatting.formatDate(version.createdAt, date: .abbreviated, time: .omitted))"
                            )
                        )
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                        if isActive {
                            Label(
                                String(appLocalized: "Active plan"),
                                systemImage: "checkmark.circle.fill"
                            )
                            .font(.subheadline)
                            .foregroundStyle(.tint)
                        }
                        if let cycle {
                            Text(AppFormatting.formatCycle(cycle))
                                .font(.subheadline)
                                .foregroundStyle(.secondaryText)
                            if cycle.isDurationCompleted {
                                PlanDurationCompletedText()
                            }
                        }
                        if let reason = version.reason, !reason.isEmpty {
                            Text(reason)
                                .font(.footnote)
                                .foregroundStyle(.secondaryText)
                        }
                    }
                    .padding(.vertical, 2)

                    if !isActive {
                        Button {
                            store.setActivePlan(plan.id)
                        } label: {
                            Label(
                                String(appLocalized: "Use as active plan"),
                                systemImage: "checkmark.circle"
                            )
                        }
                    }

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
                                .foregroundStyle(.secondaryText)
                        } else {
                            let labels = day.exercises.supersetLabels
                            ForEach(Array(day.exercises.enumerated()), id: \.offset) { idx, ex in
                                let name =
                                    store.snapshot.exercises.first { $0.id == ex.exerciseId }?.name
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
                                                .foregroundStyle(.secondaryText)
                                        }
                                        Spacer()
                                        if labels[idx].last?.isLetter == true {
                                            Image(systemName: "link")
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(.tint)
                                                .accessibilityLabel(
                                                    String(appLocalized: "Superset")
                                                )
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
        .sheet(isPresented: $showEditPlan) {
            PlanEditorView(existingPlan: plan)
        }
        .sheet(isPresented: $showAIExchange) {
            AIExchangeSheet(plan: plan)
        }
    }

    /// Choose which plan is active without opening the list of all plans.
    private var switchPlanMenu: some View {
        Menu {
            Picker(
                String(appLocalized: "Switch active plan"),
                selection: Binding(get: { plan.id }, set: { store.setActivePlan($0) })
            ) {
                ForEach(store.snapshot.plans) { plan in
                    Text(plan.name).tag(plan.id)
                }
            }
        } label: {
            Label(
                String(appLocalized: "Switch active plan"),
                systemImage: "arrow.triangle.2.circlepath"
            )
            .labelStyle(.iconOnly)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        // Without this the whole row of the list would act as the button.
        .buttonStyle(.borderless)
    }

    private func dayHeader(_ day: TrainingDay, cycle: PlanCycleStatus?, isActive: Bool) -> some View
    {
        HStack {
            Text(day.name)
            Spacer()
            // Only the active plan has a day that is trained next.
            if let state = cycle?.state(ofDay: day.id), isActive || state != .next {
                PlanDayStateLabel(state: state)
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
        if ex.warmUpSets > 0 {
            parts.append(String(appLocalized: "Warm-up sets: \(ex.warmUpSets)"))
        }
        return parts.joined(separator: " · ")
    }
}

/// Shown once all planned cycles are done. Nothing is blocked, because the user decides what comes next.
struct PlanDurationCompletedText: View {
    var body: some View {
        Text(
            String(appLocalized: "Planned duration completed. You can keep going or switch plans.")
        )
        .font(.subheadline)
        .foregroundStyle(.primary)
    }
}

#Preview {
    PlansView()
        .environment(GymStore.makePreviewStore(populated: true))
}
