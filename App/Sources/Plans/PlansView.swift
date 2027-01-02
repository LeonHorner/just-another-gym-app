import GymCore
import SwiftUI

/// The two parts of the plans tab.
enum PlansSection: Hashable {
    case trainingPlan
    case singleWorkouts
}

/// Plans tab with the active plan and the workouts that are planned on their own. All other plans are in their own list.
struct PlansView: View {
    @Environment(GymStore.self) private var store
    @Binding var openCreatePlanTrigger: Bool
    @Binding var section: PlansSection
    @State private var showCreatePlan = false
    @State private var showAIExchange = false
    @State private var editedWorkout: PlannedWorkout?
    @State private var isScrolledToTop = true

    init(
        openCreatePlanTrigger: Binding<Bool> = .constant(false),
        section: Binding<PlansSection> = .constant(.trainingPlan)
    ) {
        _openCreatePlanTrigger = openCreatePlanTrigger
        _section = section
    }

    var body: some View {
        NavigationStack {
            Group {
                if section == .singleWorkouts {
                    PlannedWorkoutsList(editedWorkout: $editedWorkout)
                } else if let plan = store.activePlan {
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
            // At the top, the blur behind the choice would also cover the large title.
            .onScrollGeometryChange(for: Bool.self) {
                $0.contentOffset.y + $0.contentInsets.top <= 1
            } action: { _, isAtTop in
                isScrolledToTop = isAtTop
            }
            .scrollEdgeEffectHidden(isScrolledToTop, for: .top)
            .safeAreaBar(edge: .top, spacing: 0) {
                sectionPicker
            }
            .navigationTitle(String(appLocalized: "Plans"))
            .toolbar {
                if section == .singleWorkouts {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            editedWorkout = PlannedWorkout(name: "", createdAt: store.now())
                        } label: {
                            Label(String(appLocalized: "Plan workout"), systemImage: "plus")
                        }
                    }
                } else if store.activePlan != nil {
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
            .sheet(item: $editedWorkout) { workout in
                PlannedWorkoutEditorView(workout: workout)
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

    private var sectionPicker: some View {
        Picker(String(appLocalized: "Plans"), selection: $section) {
            Text(String(appLocalized: "Training plan")).tag(PlansSection.trainingPlan)
            Text(String(appLocalized: "Single workouts")).tag(PlansSection.singleWorkouts)
        }
        .pickerStyle(.segmented)
        .padding(.horizontal)
        .padding(.vertical, 8)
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
    @State private var openedPage: PlanPage?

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
                    PlanPageButtons(versionCount: plan?.versions.count ?? 0, page: $openedPage)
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
        .planPage($openedPage, plan: plan)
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

/// What is rarely needed and therefore only in the menu of a plan.
private enum PlanPage {
    case history
    case aiExchange
}

private struct PlanPageButtons: View {
    let versionCount: Int
    @Binding var page: PlanPage?

    var body: some View {
        Button {
            page = .history
        } label: {
            Label(
                String(appLocalized: "Version history (\(versionCount))"),
                systemImage: "clock.arrow.circlepath"
            )
        }
        Button {
            page = .aiExchange
        } label: {
            Label(String(appLocalized: "Adapt with AI"), systemImage: "sparkles")
        }
    }
}

extension View {
    /// Opens the version history as the next page and the AI exchange as a sheet.
    fileprivate func planPage(_ page: Binding<PlanPage?>, plan: Plan?) -> some View {
        func isShown(_ expected: PlanPage) -> Binding<Bool> {
            Binding(
                get: { page.wrappedValue == expected },
                set: { if !$0, page.wrappedValue == expected { page.wrappedValue = nil } }
            )
        }
        return navigationDestination(isPresented: isShown(.history)) {
            if let plan {
                PlanVersionHistoryView(plan: plan)
            }
        }
        .sheet(isPresented: isShown(.aiExchange)) {
            if let plan {
                AIExchangeSheet(plan: plan)
            }
        }
    }
}

/// Card and days of a plan, the same for the active plan and for every other one. Only the card in the plans tab has
/// buttons for the plan; the page of a plan has all of them in its menu instead.
private struct PlanContentView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.runningTrainingDayId) private var runningDayId
    let plan: Plan
    var isInPlansTab = false
    @State private var showEditPlan = false
    @State private var openedPage: PlanPage?
    /// Days the user opened or closed. Several can be open to compare them.
    @State private var toggledDays: [UUID: Bool] = [:]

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
                                moreMenu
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

                    PlanMusclesRow(days: version.days)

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
                }

                Section(String(appLocalized: "Training days")) {
                    ForEach(version.days) { day in
                        let isExpanded = isExpanded(
                            day,
                            in: version,
                            cycle: cycle,
                            isActive: isActive
                        )
                        dayRow(day, isExpanded: isExpanded, cycle: cycle, isActive: isActive)
                        if isExpanded {
                            PlanMusclesRow(days: version.days, day: day)
                                .padding(.leading, 12)
                            exerciseRows(day)
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showEditPlan) {
            PlanEditorView(existingPlan: plan)
        }
        .planPage($openedPage, plan: plan)
    }

    private var moreMenu: some View {
        Menu {
            PlanPageButtons(versionCount: plan.versions.count, page: $openedPage)
        } label: {
            Label(String(appLocalized: "More plan actions"), systemImage: "ellipsis.circle")
                .labelStyle(.iconOnly)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        // Without this the whole row of the list would act as the button.
        .buttonStyle(.borderless)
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

    // MARK: - Days

    /// Until the user decides otherwise, only the day that matters now is open: the running one or the next one.
    private func isExpanded(
        _ day: TrainingDay,
        in version: PlanVersion,
        cycle: PlanCycleStatus?,
        isActive: Bool
    ) -> Bool {
        if let toggled = toggledDays[day.id] { return toggled }
        if version.days.count == 1 { return true }
        if let runningDayId, version.days.contains(where: { $0.id == runningDayId }) {
            return day.id == runningDayId
        }
        return isActive && day.id == cycle?.nextDay.id
    }

    private func dayRow(
        _ day: TrainingDay,
        isExpanded: Bool,
        cycle: PlanCycleStatus?,
        isActive: Bool
    ) -> some View {
        ExpandableRowButton(
            title: day.name,
            summary: AppFormatting.formatDaySummary(day.exercises),
            isExpanded: isExpanded
        ) {
            toggledDays[day.id] = !isExpanded
        } accessory: {
            // Only the active plan has a day that is trained next.
            if let state = cycle?.state(ofDay: day.id, runningDayId: runningDayId),
                isActive || state != .next
            {
                PlanDayStateLabel(state: state)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(
                        state == .next || state == .running ? Color.accentColor : .secondaryText
                    )
            }
        }
        .accessibilityAddTraits(.isHeader)
        .compactListRow()
    }

    @ViewBuilder
    private func exerciseRows(_ day: TrainingDay) -> some View {
        if day.exercises.isEmpty {
            Text(String(appLocalized: "No exercises in this day."))
                .font(.subheadline)
                .foregroundStyle(.secondaryText)
                .padding(.leading, 12)
        } else {
            PlannedExerciseRows(exercises: day.exercises, leadingPadding: 12, showsNotes: false)
        }
    }
}

/// Marks an exercise that belongs to a superset.
struct SupersetIcon: View {
    var body: some View {
        Image(systemName: "link")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.tint)
            .accessibilityLabel(String(appLocalized: "Superset"))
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
