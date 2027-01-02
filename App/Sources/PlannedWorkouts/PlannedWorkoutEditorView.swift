import GymCore
import SwiftUI

/// Creates a planned single workout or changes the stored one with the same id.
struct PlannedWorkoutEditorView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private let id: UUID
    private let original: PlannedWorkoutDraft
    @State private var draft: PlannedWorkoutDraft
    @State private var openExercises: Set<PlanEditorExerciseKey> = []
    @State private var isAddingExercise = false

    init(workout: PlannedWorkout) {
        id = workout.id
        let original = PlannedWorkoutDraft(workout)
        self.original = original
        _draft = State(initialValue: original)
    }

    private var isStored: Bool {
        store.snapshot.plannedWorkouts.contains { $0.id == id }
    }

    private var hasDate: Binding<Bool> {
        Binding(
            get: { draft.day != nil },
            set: { isOn in
                withAnimation {
                    draft.day =
                        isOn
                        ? original.day ?? CalendarDay(store.now(), calendar: .current) : nil
                }
            }
        )
    }

    private var date: Binding<Date> {
        Binding(
            get: { draft.day?.start(in: .current) ?? store.now() },
            set: { draft.day = CalendarDay($0, calendar: .current) }
        )
    }

    /// Inactive gyms are only offered while one is chosen.
    private var gyms: [Gym] {
        store.snapshot.gyms.filter { !$0.isInactive || $0.id == draft.gymId }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledTextField(
                        title: String(appLocalized: "Name"),
                        placeholder: String(appLocalized: "e.g., Hotel workout"),
                        text: $draft.name
                    )
                    Toggle(String(appLocalized: "Date"), isOn: hasDate)
                    if draft.day != nil {
                        DatePicker(
                            String(appLocalized: "Day"),
                            selection: date,
                            in: PlannedWorkoutDraft.selectableDays(
                                today: store.now(),
                                chosen: draft.day,
                                calendar: .current
                            ),
                            displayedComponents: .date
                        )
                        .environment(\.locale, AppFormatting.dateLocale)
                    }
                    if !gyms.isEmpty {
                        Picker(String(appLocalized: "Gym"), selection: $draft.gymId) {
                            Text(String(appLocalized: "Choose at the start")).tag(UUID?.none)
                            ForEach(gyms) { gym in
                                Text(gym.name).tag(UUID?.some(gym.id))
                            }
                        }
                    }
                    LabeledTextField(
                        title: String(appLocalized: "Note (optional)"),
                        placeholder: String(appLocalized: "e.g., only dumbbells available"),
                        text: $draft.note,
                        axis: .vertical,
                        lineLimit: 1...4
                    )
                }

                Section(String(appLocalized: "Exercises")) {
                    PlanExerciseRows(
                        draft: $draft.plan,
                        openExercises: $openExercises,
                        dayIndex: 0,
                        showsNote: true
                    ) {
                        isAddingExercise = true
                    }
                }
            }
            .dismissibleKeyboard()
            // Short, because the title stands between two buttons.
            .navigationTitle(
                isStored ? String(appLocalized: "Edit") : String(appLocalized: "Plan ahead")
            )
            .navigationBarTitleDisplayMode(.inline)
            .confirmsDiscardingChanges(draft.hasChanges(from: original)) { dismiss() }
            .safeAreaInset(edge: .bottom) {
                if draft.plan.canUndoRemoval {
                    UndoBanner(message: String(appLocalized: "Exercise removed")) {
                        draft.plan.undoRemoval()
                    } onDismiss: {
                        draft.plan.dismissUndo()
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(appLocalized: "Save")) {
                        store.savePlannedWorkout(draft.result)
                        dismiss()
                    }
                    .disabled(!draft.isValid)
                }
            }
            .sheet(isPresented: $isAddingExercise) {
                AddExerciseSheet(gymId: draft.gymId ?? store.lastSelectedGymId) { exerciseId in
                    openExercises.insert(draft.plan.addExercise(exerciseId, toDay: 0))
                }
            }
        }
    }
}

#Preview {
    PlannedWorkoutEditorView(
        workout: PlannedWorkout(name: "", createdAt: Date(timeIntervalSince1970: 0))
    )
    .environment(GymStore.makePreviewStore(populated: true))
}
