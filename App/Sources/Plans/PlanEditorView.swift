import GymCore
import SwiftUI

/// Creates a new plan or edits an existing plan, always saving edits as a new `PlanVersion`
/// with timestamp and change reason (never mutating past versions).
struct PlanEditorView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    /// Longest duration offered; an imported plan can have a longer one.
    private static let maxDurationCycles = 52

    let existingPlan: Plan?

    private let original: PlanDraft
    @State private var draft: PlanDraft
    @State private var addExerciseForDayIndex: Int?
    @State private var newDayName = ""
    @State private var showAddDayAlert = false
    @State private var dayToRename: TrainingDay?
    @State private var openItems: PlanEditorOpenItems
    @State private var confirmDeletePlan = false

    /// `openItems` is what is open at the start; by default everything of a new plan or a plan with a single day.
    init(existingPlan: Plan?, openItems: PlanEditorOpenItems? = nil) {
        self.existingPlan = existingPlan
        let original = PlanDraft(plan: existingPlan, firstDayName: String(appLocalized: "Day 1"))
        self.original = original
        _draft = State(initialValue: original)
        _openItems = State(
            initialValue: openItems
                ?? PlanEditorOpenItems(
                    details: existingPlan == nil,
                    dayIds: original.days.count == 1 ? Set(original.days.map(\.id)) : []
                )
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                detailsSection

                // Follows the draft, so that gaps show before the plan is saved.
                PlanMusclesRow(days: draft.days)

                Section {
                    ForEach(Array(draft.days.enumerated()), id: \.element.id) { dayIdx, day in
                        dayRow(dayIdx, day: day)
                        if openItems.dayIds.contains(day.id) {
                            exerciseRows(dayIdx, day: day)
                        }
                    }
                } header: {
                    HStack {
                        Text(String(appLocalized: "Training days"))
                        Spacer()
                        Button {
                            newDayName = ""
                            showAddDayAlert = true
                        } label: {
                            Label(String(appLocalized: "Day"), systemImage: "plus")
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel(String(appLocalized: "Add training day"))
                    }
                }

                if existingPlan != nil {
                    Section {
                        Button(role: .destructive) {
                            confirmDeletePlan = true
                        } label: {
                            Label(String(appLocalized: "Delete plan"), systemImage: "trash")
                        }
                    }
                }
            }
            .dismissibleKeyboard()
            .navigationTitle(
                existingPlan == nil
                    ? String(appLocalized: "New plan") : String(appLocalized: "Edit plan")
            )
            .confirmsDiscardingChanges(draft.hasChanges(from: original)) { dismiss() }
            .safeAreaInset(edge: .bottom) {
                if draft.canUndoRemoval {
                    UndoBanner(
                        message: draft.removedDay
                            ? String(appLocalized: "Day removed")
                            : String(appLocalized: "Exercise removed")
                    ) {
                        draft.undoRemoval()
                    } onDismiss: {
                        draft.dismissUndo()
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(appLocalized: "Save version")) {
                        savePlanVersion()
                    }
                    .disabled(!draft.isValid)
                }
            }
            .alert(String(appLocalized: "New training day"), isPresented: $showAddDayAlert) {
                TextField(String(appLocalized: "Day name (e.g., Push, Legs)"), text: $newDayName)
                Button(String(appLocalized: "Cancel"), role: .cancel) { newDayName = "" }
                Button(String(appLocalized: "Add")) {
                    let trimmed = newDayName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        let day = TrainingDay(name: trimmed)
                        withAnimation {
                            draft.days.append(day)
                            openItems.dayIds.insert(day.id)
                        }
                    }
                    newDayName = ""
                }
            }
            .alert(
                String(appLocalized: "Rename day"),
                isPresented: Binding(
                    get: { dayToRename != nil },
                    set: { if !$0 { dayToRename = nil } }
                ),
                presenting: dayToRename
            ) { day in
                TextField(String(appLocalized: "Day name (e.g., Push, Legs)"), text: $newDayName)
                Button(String(appLocalized: "Cancel"), role: .cancel) {}
                Button(String(appLocalized: "Rename")) {
                    draft.renameDay(id: day.id, to: newDayName)
                }
            }
            .confirmationDialog(
                String(appLocalized: "Delete this plan?"),
                isPresented: $confirmDeletePlan,
                titleVisibility: .visible
            ) {
                Button(String(appLocalized: "Delete plan"), role: .destructive) {
                    if let existingPlan {
                        store.deletePlan(id: existingPlan.id)
                    }
                    dismiss()
                }
                Button(String(appLocalized: "Cancel"), role: .cancel) {}
            } message: {
                Text(String(appLocalized: "Logged workouts and exercises stay intact."))
            }
            .sheet(
                item: Binding(
                    get: { addExerciseForDayIndex.map(DayIndexWrapper.init) },
                    set: { if $0 == nil { addExerciseForDayIndex = nil } }
                )
            ) { wrapper in
                AddExerciseSheet(gymId: store.lastSelectedGymId) { exerciseId in
                    guard draft.days.indices.contains(wrapper.index) else { return }
                    openItems.exercises.insert(
                        draft.addExercise(exerciseId, toDay: wrapper.index)
                    )
                }
            }
        }
        // Also while the page with the muscles covers the form.
        .interactiveDismissDisabled(draft.hasChanges(from: original))
    }

    // MARK: - Plan details

    private var detailsSection: some View {
        Section {
            ExpandableRowButton(
                title: draft.name.isEmpty ? String(appLocalized: "Plan details") : draft.name,
                summary: existingPlan == nil
                    ? String(appLocalized: "Name, note, duration")
                    : String(appLocalized: "Name, reason for change, duration"),
                isExpanded: openItems.details
            ) {
                openItems.details.toggle()
            }
            .compactListRow()
            if openItems.details {
                LabeledTextField(
                    title: String(appLocalized: "Plan name"),
                    placeholder: String(appLocalized: "e.g., Push / Pull / Legs"),
                    text: $draft.name
                )
                LabeledTextField(
                    title: existingPlan == nil
                        ? String(appLocalized: "Note (optional)")
                        : String(appLocalized: "Reason for change"),
                    placeholder: existingPlan == nil
                        ? String(appLocalized: "Initial note (optional)")
                        : String(appLocalized: "Saved with this plan version"),
                    text: $draft.reason
                )
                Picker(String(appLocalized: "Plan duration"), selection: $draft.durationCycles) {
                    Text(AppFormatting.formatPlanDuration(nil)).tag(Int?.none)
                    ForEach(
                        1...max(Self.maxDurationCycles, draft.durationCycles ?? 0),
                        id: \.self
                    ) { cycles in
                        Text(AppFormatting.formatPlanDuration(cycles)).tag(Int?.some(cycles))
                    }
                }
            }
        } footer: {
            if openItems.details {
                Text(
                    String(
                        appLocalized: "A cycle ends once every training day is trained or skipped."
                    )
                )
            }
        }
    }

    // MARK: - Days

    private func dayRow(_ dayIdx: Int, day: TrainingDay) -> some View {
        let isExpanded = openItems.dayIds.contains(day.id)
        return HStack(spacing: 4) {
            ExpandableRowButton(
                title: day.name,
                summary: AppFormatting.formatDaySummary(day.exercises),
                isExpanded: isExpanded
            ) {
                if isExpanded {
                    openItems.dayIds.remove(day.id)
                } else {
                    openItems.dayIds.insert(day.id)
                }
            }
            .accessibilityAddTraits(.isHeader)
            dayActionsMenu(dayIdx, day: day)
        }
        .compactListRow()
    }

    @ViewBuilder
    private func exerciseRows(_ dayIdx: Int, day: TrainingDay) -> some View {
        PlanMusclesRow(days: draft.days, day: day)
            .padding(.leading, 12)

        PlanExerciseRows(
            draft: $draft,
            openExercises: $openItems.exercises,
            dayIndex: dayIdx,
            leadingPadding: 12
        ) {
            addExerciseForDayIndex = dayIdx
        }
    }

    private func dayActionsMenu(_ dayIdx: Int, day: TrainingDay) -> some View {
        Menu {
            Button {
                newDayName = day.name
                dayToRename = day
            } label: {
                Label(String(appLocalized: "Rename"), systemImage: "pencil")
            }
            if dayIdx > 0 {
                Button {
                    withAnimation { draft.moveDay(at: dayIdx, by: -1) }
                } label: {
                    Label(String(appLocalized: "Move up"), systemImage: "arrow.up")
                }
            }
            if dayIdx < draft.days.count - 1 {
                Button {
                    withAnimation { draft.moveDay(at: dayIdx, by: 1) }
                } label: {
                    Label(String(appLocalized: "Move down"), systemImage: "arrow.down")
                }
            }
            // A plan keeps at least one day.
            if draft.days.count > 1 {
                Divider()
                Button(role: .destructive) {
                    withAnimation { draft.removeDay(at: dayIdx) }
                } label: {
                    Label(String(appLocalized: "Remove day"), systemImage: "trash")
                }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.title3)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("\(String(appLocalized: "Actions")), \(day.name)")
    }

    private func savePlanVersion() {
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let version = draft.version(
            createdAt: store.now(),
            reasonFallback: existingPlan == nil
                ? String(appLocalized: "Initial plan") : String(appLocalized: "Updated plan"),
            dayFallback: { String(appLocalized: "Day \($0 + 1)") }
        )
        if let existingPlan {
            if draft.needsNewVersion(comparedTo: original) {
                store.appendPlanVersion(version, toPlan: existingPlan.id, newName: name)
            }
            store.setPlanDuration(draft.durationCycles, ofPlan: existingPlan.id)
        } else {
            let created = store.createPlan(
                name: name,
                initialVersion: version,
                durationCycles: draft.durationCycles
            )
            store.setActivePlan(created.id)
        }
        dismiss()
    }
}

private struct DayIndexWrapper: Identifiable {
    let index: Int
    var id: Int { index }
}
