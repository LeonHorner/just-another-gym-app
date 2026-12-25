import GymCore
import SwiftUI

/// Shows a saved workout read-only. Editing and deleting require the explicit edit mode.
/// Needs a surrounding `NavigationStack`, either as its root in a sheet or pushed onto it.
struct SessionEditorView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var editing: SessionEditing
    @State private var confirmDelete = false
    @State private var confirmDiscard = false
    @State private var showAddExercise = false
    /// Kept while the workout is open, so that the card can confirm the updated plan.
    @State private var planUpdate: PlanUpdate?

    /// A pushed workout is left with the back button instead of "Done".
    private let isPushed: Bool

    init(session: WorkoutSession, isPushed: Bool = false) {
        self.isPushed = isPushed
        _editing = State(initialValue: SessionEditing(session: session))
    }

    private var weightUnit: WeightUnit {
        store.weightUnit(forGym: editing.session.gymId)
    }

    var body: some View {
        List {
            detailsSection

            if let planUpdate, !editing.isEditing {
                Section {
                    PlanUpdateCard(update: planUpdate, workoutDate: editing.session.startedAt)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            }

            ForEach(editing.session.exercises.indices, id: \.self) { exIdx in
                exerciseSection(exIdx)
            }

            if editing.isEditing {
                Section {
                    Button {
                        showAddExercise = true
                    } label: {
                        Label(String(appLocalized: "Add exercise"), systemImage: "plus.circle")
                    }
                }
                Section {
                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Label(String(appLocalized: "Delete workout"), systemImage: "trash")
                    }
                }
            }
        }
        .dismissibleKeyboard()
        .onAppear {
            if planUpdate == nil { planUpdate = store.planUpdate(for: editing.session) }
        }
        .navigationTitle(
            editing.isEditing
                ? String(appLocalized: "Edit workout") : store.workoutTitle(for: editing.session)
        )
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .interactiveDismissDisabled(editing.isEditing)
        // Also turns off swiping back, so that changes are not lost by accident.
        .navigationBarBackButtonHidden(editing.isEditing)
        .sheet(isPresented: $showAddExercise) {
            VariantPickerSheet(
                title: String(appLocalized: "Add exercise"),
                options: VariantOption.sorted(
                    store.snapshot.variants,
                    exercises: store.snapshot.exercises
                )
            ) { id in
                editing.addExercise(variantId: id, history: store.snapshot.sessions)
            }
        }
        .alert(String(appLocalized: "Discard changes?"), isPresented: $confirmDiscard) {
            Button(String(appLocalized: "Discard"), role: .destructive) { editing.cancel() }
            Button(String(appLocalized: "Keep editing"), role: .cancel) {}
        } message: {
            Text(String(appLocalized: "Your changes have not been saved yet."))
        }
        .confirmationDialog(
            String(appLocalized: "Delete this workout?"),
            isPresented: $confirmDelete,
            titleVisibility: .visible
        ) {
            Button(String(appLocalized: "Delete"), role: .destructive) {
                store.deleteSession(id: editing.session.id)
                dismiss()
            }
            Button(String(appLocalized: "Cancel"), role: .cancel) {}
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if editing.isEditing {
            ToolbarItem(placement: .cancellationAction) {
                Button(String(appLocalized: "Cancel")) {
                    // Commits the focused number field before the draft is compared.
                    Keyboard.dismiss()
                    if editing.hasChanges {
                        confirmDiscard = true
                    } else {
                        editing.cancel()
                    }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(String(appLocalized: "Save")) {
                    // Commits the focused number field before the draft is read.
                    Keyboard.dismiss()
                    if let changed = editing.commit() {
                        store.saveSession(changed)
                        planUpdate = nil
                    }
                }
            }
        } else {
            if !isPushed {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(appLocalized: "Done")) { dismiss() }
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button(String(appLocalized: "Edit")) { editing.begin() }
            }
        }
    }

    // MARK: - Sections

    private var detailsSection: some View {
        Section(String(appLocalized: "Details")) {
            if editing.isEditing {
                DatePicker(String(appLocalized: "Date"), selection: $editing.session.startedAt)
            } else {
                LabeledContent(
                    String(appLocalized: "Date"),
                    value: AppFormatting.formatDate(
                        editing.session.startedAt,
                        date: .abbreviated,
                        time: .shortened
                    )
                )
                if let gymName = store.snapshot.gyms.first(where: { $0.id == editing.session.gymId }
                )?.name {
                    LabeledContent(String(appLocalized: "Gym"), value: gymName)
                }
            }
            LabeledContent(
                String(appLocalized: "Duration"),
                value: AppFormatting.formatDuration(seconds: editing.session.durationSeconds)
            )
        }
    }

    private func exerciseSection(_ exIdx: Int) -> some View {
        let entry = editing.session.exercises[exIdx]
        let variant = store.snapshot.variants.first { $0.id == entry.variantId }
        let exercise = variant.flatMap { v in
            store.snapshot.exercises.first { $0.id == v.exerciseId }
        }
        let title = [
            exercise?.name ?? String(appLocalized: "Exercise"),
            store.variantLabel(id: entry.variantId),
        ]
        .compactMap { $0 }
        .joined(separator: " · ")
        return Section(title) {
            if editing.isEditing {
                if !dynamicTypeSize.isAccessibilitySize {
                    editHeader
                }
                ForEach(entry.sets.indices, id: \.self) { setIdx in
                    if dynamicTypeSize.isAccessibilitySize {
                        stackedEditRow(exIdx: exIdx, setIdx: setIdx)
                    } else {
                        inlineEditRow(exIdx: exIdx, setIdx: setIdx)
                    }
                }
                .onDelete { offsets in
                    editing.session.exercises[exIdx].sets.remove(atOffsets: offsets)
                }
                Button {
                    let last = entry.sets.last
                    editing.session.exercises[exIdx].sets.append(
                        WorkoutSet(type: .working, weight: last?.weight, reps: last?.reps)
                    )
                } label: {
                    Label(String(appLocalized: "Add set"), systemImage: "plus.circle")
                }
                TextField(String(appLocalized: "Note"), text: noteBinding(exIdx), axis: .vertical)
            } else {
                ForEach(entry.sets.indices, id: \.self) { setIdx in
                    readOnlyRow(
                        entry.sets[setIdx],
                        title: setTitle(exIdx: exIdx, setIdx: setIdx),
                        kind: variant?.weightKind ?? .absolute
                    )
                }
                if let note = entry.note, !note.isEmpty {
                    Label(note, systemImage: "note.text")
                        .font(.subheadline)
                        .foregroundStyle(.secondaryText)
                }
            }
        }
    }

    // MARK: - Rows

    private func readOnlyRow(_ set: WorkoutSet, title: String, kind: WeightKind) -> some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(
                    set.type == .warmUp ? AppTheme.warningText(for: colorScheme) : .secondaryText
                )
            if !dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: 8)
            }
            Text(AppFormatting.formatLoggedSet(set, kind: kind, unit: weightUnit))
                .font(.body.weight(.medium))
                .monospacedDigit()
            if let rir = set.rir {
                Text(String(appLocalized: "RIR \(rir)"))
                    .font(.subheadline)
                    .foregroundStyle(.secondaryText)
                    .monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var editHeader: some View {
        HStack {
            Text(String(appLocalized: "SET"))
                .frame(width: 28, alignment: .leading)
            Text(weightUnit.rawValue.uppercased())
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(" ")
                .frame(width: 14)
            Text(String(appLocalized: "REPS"))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.secondaryText)
    }

    private func inlineEditRow(exIdx: Int, setIdx: Int) -> some View {
        let isWarmUp = editing.session.exercises[exIdx].sets[setIdx].type == .warmUp
        return HStack {
            setTypeMenu(exIdx: exIdx, setIdx: setIdx) {
                Text(isWarmUp ? "W" : "\(workingSetNumber(exIdx: exIdx, setIdx: setIdx))")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(
                        isWarmUp ? AppTheme.warningText(for: colorScheme) : Color.secondaryText
                    )
                    .frame(width: 28, alignment: .leading)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            weightField(exIdx: exIdx, setIdx: setIdx)
            Text("×")
                .foregroundStyle(.secondaryText)
            repsField(exIdx: exIdx, setIdx: setIdx)
        }
    }

    private func stackedEditRow(exIdx: Int, setIdx: Int) -> some View {
        let set = editing.session.exercises[exIdx].sets[setIdx]
        return VStack(alignment: .leading, spacing: 8) {
            setTypeMenu(exIdx: exIdx, setIdx: setIdx) {
                Text(setTitle(exIdx: exIdx, setIdx: setIdx))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(
                        set.type == .warmUp
                            ? AppTheme.warningText(for: colorScheme) : Color.secondaryText
                    )
                    .frame(minHeight: 44)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(weightUnit.rawValue.uppercased())
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondaryText)
                weightField(exIdx: exIdx, setIdx: setIdx)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(String(appLocalized: "Reps"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondaryText)
                repsField(exIdx: exIdx, setIdx: setIdx)
            }
        }
        .padding(.vertical, 4)
    }

    private func weightField(exIdx: Int, setIdx: Int) -> some View {
        TextField(
            weightUnit.rawValue,
            value: weightBinding(exIdx: exIdx, setIdx: setIdx),
            format: .number
        )
        .keyboardType(.decimalPad)
        .textFieldStyle(.roundedBorder)
    }

    private func repsField(exIdx: Int, setIdx: Int) -> some View {
        TextField(
            String(appLocalized: "Reps"),
            value: setBinding(exIdx: exIdx, setIdx: setIdx, \.reps),
            format: .number
        )
        .keyboardType(.numberPad)
        .textFieldStyle(.roundedBorder)
    }

    private func setTypeMenu(exIdx: Int, setIdx: Int, @ViewBuilder label: () -> some View)
        -> some View
    {
        Menu {
            Picker(
                String(appLocalized: "Set type"),
                selection: setTypeBinding(exIdx: exIdx, setIdx: setIdx)
            ) {
                Text(String(appLocalized: "Working set")).tag(SetType.working)
                Text(String(appLocalized: "Warm-up")).tag(SetType.warmUp)
            }
        } label: {
            label()
        }
        .accessibilityLabel(setTitle(exIdx: exIdx, setIdx: setIdx))
        .accessibilityHint(String(appLocalized: "Set type"))
    }

    private func setTitle(exIdx: Int, setIdx: Int) -> String {
        editing.session.exercises[exIdx].sets[setIdx].type == .warmUp
            ? String(appLocalized: "Warm-up")
            : String(appLocalized: "Set \(workingSetNumber(exIdx: exIdx, setIdx: setIdx))")
    }

    private func workingSetNumber(exIdx: Int, setIdx: Int) -> Int {
        SessionEditing.workingSetNumber(at: setIdx, in: editing.session.exercises[exIdx].sets)
    }

    // MARK: - Bindings

    /// Converts between the stored weight and the number in the unit of the gym.
    private func weightBinding(exIdx: Int, setIdx: Int) -> Binding<Double?> {
        let stored = setBinding(exIdx: exIdx, setIdx: setIdx, \.weight)
        let unit = weightUnit
        return Binding(
            get: { stored.wrappedValue.map { unit.value(fromKilograms: $0) } },
            set: { value in
                // Fields also write their unchanged value back, which must not round the stored weight.
                stored.wrappedValue = value.map {
                    unit.kilograms(fromValue: $0, replacing: stored.wrappedValue)
                }
            }
        )
    }

    /// Tolerates a field that commits its value after its set was deleted.
    private func setBinding<Value: Sendable>(
        exIdx: Int,
        setIdx: Int,
        _ keyPath: WritableKeyPath<WorkoutSet, Value?> & Sendable
    ) -> Binding<Value?> {
        Binding(
            get: {
                guard containsSet(exIdx: exIdx, setIdx: setIdx) else { return nil }
                return editing.session.exercises[exIdx].sets[setIdx][keyPath: keyPath]
            },
            set: { value in
                guard containsSet(exIdx: exIdx, setIdx: setIdx) else { return }
                editing.session.exercises[exIdx].sets[setIdx][keyPath: keyPath] = value
            }
        )
    }

    private func setTypeBinding(exIdx: Int, setIdx: Int) -> Binding<SetType> {
        Binding(
            get: {
                containsSet(exIdx: exIdx, setIdx: setIdx)
                    ? editing.session.exercises[exIdx].sets[setIdx].type : .working
            },
            set: { type in
                guard containsSet(exIdx: exIdx, setIdx: setIdx) else { return }
                editing.session.exercises[exIdx].sets[setIdx].type = type
            }
        )
    }

    private func containsSet(exIdx: Int, setIdx: Int) -> Bool {
        editing.session.exercises.indices.contains(exIdx)
            && editing.session.exercises[exIdx].sets.indices.contains(setIdx)
    }

    private func noteBinding(_ exIdx: Int) -> Binding<String> {
        Binding(
            get: { editing.session.exercises[exIdx].note ?? "" },
            set: { editing.session.exercises[exIdx].note = $0.isEmpty ? nil : $0 }
        )
    }
}
