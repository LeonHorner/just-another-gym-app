import GymCore
import SwiftUI

/// Editing context passed to the slide-up numeric overlay.
struct SetInputContext: Identifiable, Equatable {
    enum Field: Hashable {
        case weight
        case reps
        case rir
    }

    let id = UUID()
    let exerciseIndex: Int
    let setIndex: Int
    let initialField: Field
}

/// Guided full-screen workout. Arranges the exercise strip, the cards of each exercise, the rest
/// timer and the main button, and presents everything they open.
struct ActiveWorkoutView: View {
    @Environment(GymStore.self) private var store
    @Bindable var viewModel: ActiveWorkoutViewModel
    @Bindable var restTimer: RestTimerController
    let onMinimize: () -> Void
    let onFinished: (WorkoutSession) -> Void
    let onDiscarded: () -> Void

    @State private var inputContext: SetInputContext?
    @State private var showDayOverview = false
    @State private var showAddExercise = false
    @State private var substitutingItemId: UUID?
    @State private var showFinishSheet = false
    @State private var finishAfterOverview = false
    @State private var showLinkSuperset = false
    @State private var showCreateVariant = false
    @State private var showExerciseDetails = false
    @State private var showPlateSets = false
    /// The variant whose machine settings are being edited.
    @State private var settingsVariant: Variant?
    /// The exercise whose rest is being changed.
    @State private var restItem: ActiveExerciseItem?
    @State private var hapticSuccessCount = 0

    /// Unit of the gym of this workout.
    private var weightUnit: WeightUnit {
        store.weightUnit(forGym: viewModel.gymId)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ExerciseStrip(
                    viewModel: viewModel,
                    onAddExercise: { showAddExercise = true },
                    onRemove: removeExercise(at:)
                )

                if viewModel.exercises.isEmpty {
                    ScrollView {
                        emptyWorkoutPrompt
                            .padding(.horizontal)
                            .padding(.vertical, 12)
                    }
                } else {
                    TabView(selection: $viewModel.selectedExerciseIndex) {
                        ForEach(Array(viewModel.exercises.enumerated()), id: \.element.id) {
                            index,
                            item in
                            ScrollView {
                                VStack(alignment: .leading, spacing: 14) {
                                    ExerciseHeaderCard(
                                        viewModel: viewModel,
                                        item: item,
                                        index: index,
                                        gym: currentGym,
                                        weightUnit: weightUnit
                                    ) { action in
                                        handle(action, for: item, at: index)
                                    }

                                    if item.variantId == nil {
                                        MissingVariantCard(
                                            viewModel: viewModel,
                                            item: item,
                                            index: index
                                        ) {
                                            showCreateVariant = true
                                        }
                                    } else {
                                        SetTableCard(
                                            viewModel: viewModel,
                                            item: item,
                                            exerciseIndex: index,
                                            weightUnit: weightUnit,
                                            onEdit: { editSet($0, ofExerciseAt: index, field: $1) },
                                            onCheckOff: { checkOffSet($0, of: item, at: index) },
                                            onEditRest: { restItem = item }
                                        )
                                    }
                                }
                                .padding(.horizontal)
                                .padding(.vertical, 12)
                            }
                            .tag(index)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                }

                if viewModel.undoDeletedSet != nil {
                    UndoBanner(message: String(appLocalized: "Set deleted")) {
                        viewModel.restoreDeletedSet(store: store)
                    } onDismiss: {
                        viewModel.dismissUndo()
                    }
                } else if viewModel.undoRemovedExercise != nil {
                    UndoBanner(message: String(appLocalized: "Exercise removed")) {
                        viewModel.restoreRemovedExercise()
                    } onDismiss: {
                        viewModel.dismissUndo()
                    }
                }

                RestTimerPill(viewModel: viewModel, restTimer: restTimer)

                if let index = validCurrentIndex {
                    let item = viewModel.exercises[index]
                    if item.variantId != nil || item.isSkipped {
                        WorkoutActionBar(
                            viewModel: viewModel,
                            item: item,
                            index: index,
                            weightUnit: weightUnit,
                            onCheckOff: { checkOffSet($0, of: item, at: index) },
                            onFinish: { showFinishSheet = true }
                        )
                    }
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        onMinimize()
                    } label: {
                        Image(systemName: "chevron.down")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel(String(appLocalized: "Minimize workout"))
                }

                ToolbarItem(placement: .principal) {
                    VStack(spacing: 1) {
                        Text(toolbarTitle)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        HStack(spacing: 4) {
                            Text(viewModel.startedAt, style: .timer)
                                .monospacedDigit()
                            Text(verbatim: "·")
                            Text(
                                String(
                                    appLocalized:
                                        "\(viewModel.completedWorkingSetCount)/\(viewModel.totalWorkingSetCount) sets"
                                )
                            )
                        }
                        .font(.caption2)
                        .foregroundStyle(.secondaryText)
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showDayOverview = true
                    } label: {
                        Image(systemName: "list.bullet")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel(String(appLocalized: "Workout overview"))
                }
            }
            .sensoryFeedback(.success, trigger: hapticSuccessCount)
            .alert(
                String(appLocalized: "Rest timer notifications"),
                isPresented: $restTimer.showNotificationExplanation
            ) {
                Button(String(appLocalized: "Not now"), role: .cancel) {
                    restTimer.dismissNotificationExplanation()
                }
                Button(String(appLocalized: "Allow notifications")) {
                    restTimer.confirmNotificationPermission()
                }
            } message: {
                Text(
                    String(
                        appLocalized:
                            "Get a local alert when your rest ends while the app is in the background. Everything works without notifications too."
                    )
                )
            }
            .sheet(item: $inputContext) { ctx in
                SetInputOverlayView(
                    viewModel: viewModel,
                    exerciseIndex: ctx.exerciseIndex,
                    setIndex: ctx.setIndex,
                    initialField: ctx.initialField,
                    onCheckedOff: {
                        hapticSuccessCount += 1
                        announce(viewModel.lastAnnouncement)
                    }
                )
            }
            .sheet(isPresented: $viewModel.showsBreakNotice) {
                BreakNoticeSheet(viewModel: viewModel)
            }
            .sheet(isPresented: $showExerciseDetails) {
                if let index = validCurrentIndex {
                    ActiveExerciseDetailSheet(viewModel: viewModel, exerciseIndex: index)
                }
            }
            .sheet(isPresented: $showPlateSets) {
                if let gymId = viewModel.gymId, let variantId = viewModel.currentExercise?.variantId
                {
                    PlateSetPickerSheet(gymId: gymId, variantId: variantId)
                }
            }
            .sheet(item: $settingsVariant) { variant in
                MachineSettingsSheet(
                    variant: variant,
                    exerciseName: store.snapshot.exercises.first { $0.id == variant.exerciseId }?
                        .name
                )
            }
            .sheet(item: $restItem) { item in
                ExerciseRestSheet(
                    exerciseName: store.snapshot.exercises.first { $0.id == item.exerciseId }?.name
                        ?? String(appLocalized: "Exercise"),
                    seconds: item.restSeconds
                ) { seconds in
                    if let index = viewModel.exercises.firstIndex(where: { $0.id == item.id }) {
                        viewModel.updateRest(exerciseIndex: index, seconds: seconds)
                    }
                }
            }
            .sheet(isPresented: $showDayOverview, onDismiss: showFinishSheetIfRequested) {
                DayOverviewSheet(viewModel: viewModel) {
                    finishAfterOverview = true
                }
            }
            .sheet(isPresented: $showAddExercise) {
                AddExerciseSheet(gymId: viewModel.gymId) { exerciseId in
                    viewModel.addExercise(exerciseId: exerciseId, store: store)
                }
            }
            .sheet(
                isPresented: Binding(
                    get: { substitutingItemId != nil },
                    set: { if !$0 { substitutingItemId = nil } }
                )
            ) {
                AddExerciseSheet(
                    gymId: viewModel.gymId,
                    substituting: viewModel.exercises.first { $0.id == substitutingItemId }
                        .flatMap { item in
                            store.snapshot.exercises.first { $0.id == item.exerciseId }
                        }
                ) { exerciseId in
                    if let index = viewModel.exercises.firstIndex(where: {
                        $0.id == substitutingItemId
                    }) {
                        viewModel.substituteExercise(at: index, with: exerciseId, store: store)
                    }
                }
            }
            .sheet(isPresented: $showLinkSuperset) {
                if let index = validCurrentIndex {
                    LinkSupersetSheet(viewModel: viewModel, sourceIndex: index)
                }
            }
            .sheet(isPresented: $showFinishSheet) {
                FinishWorkoutSheet(
                    viewModel: viewModel,
                    onSave: {
                        if let session = viewModel.saveSession(to: store) {
                            onFinished(session)
                        } else {
                            // The root view reports the storage error; the workout stays active.
                            onMinimize()
                        }
                    },
                    onDiscard: {
                        onDiscarded()
                    }
                )
            }
            .sheet(isPresented: $showCreateVariant) {
                if let index = validCurrentIndex {
                    NavigationStack {
                        VariantEditorView(
                            exerciseId: viewModel.exercises[index].exerciseId,
                            existingVariant: nil,
                            isPresentedModally: true,
                            weightUnit: weightUnit
                        ) { saved in
                            viewModel.refreshVariant(saved, forExerciseAt: index, store: store)
                        }
                    }
                }
            }
        }
    }

    /// The finish sheet can only be presented once the overview is gone.
    private func showFinishSheetIfRequested() {
        guard finishAfterOverview else { return }
        finishAfterOverview = false
        showFinishSheet = true
    }

    private var currentGym: Gym? {
        store.snapshot.gyms.first { $0.id == viewModel.gymId }
    }

    private var toolbarTitle: String {
        if let gym = currentGym {
            return "\(viewModel.title) · \(gym.name)"
        }
        return viewModel.title
    }

    private var validCurrentIndex: Int? {
        viewModel.exercises.indices.contains(viewModel.selectedExerciseIndex)
            ? viewModel.selectedExerciseIndex
            : nil
    }

    private var emptyWorkoutPrompt: some View {
        ContentUnavailableView {
            Label(String(appLocalized: "Free workout"), systemImage: "plus.circle")
        } description: {
            Text(
                String(
                    appLocalized:
                        "Add an exercise to begin recording sets. Free workouts never shift your plan cycle."
                )
            )
        } actions: {
            Button(String(appLocalized: "Add exercise")) {
                showAddExercise = true
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(.top, 40)
    }

    private func removeExercise(at index: Int) {
        inputContext = nil
        viewModel.removeExercise(at: index)
        announce(String(appLocalized: "Exercise removed"))
    }

    private func handle(
        _ action: ExerciseHeaderCard.Action,
        for item: ActiveExerciseItem,
        at index: Int
    ) {
        switch action {
        case .showDetails: showExerciseDetails = true
        case .linkSuperset: showLinkSuperset = true
        case .substitute: substitutingItemId = item.id
        case .remove: removeExercise(at: index)
        case .editSettings(let variant): settingsVariant = variant
        case .choosePlateSet: showPlateSets = true
        }
    }

    private func editSet(
        _ setIndex: Int,
        ofExerciseAt index: Int,
        field: SetInputContext.Field
    ) {
        inputContext = SetInputContext(
            exerciseIndex: index,
            setIndex: setIndex,
            initialField: field
        )
    }

    /// Asks for a missing value instead of logging the set without it.
    private func checkOffSet(_ setIndex: Int, of item: ActiveExerciseItem, at index: Int) {
        let row = item.sets[setIndex]
        let variant = store.snapshot.variants.first { $0.id == item.variantId }
        if !row.isCompleted,
            let problem = SetInputRules.problem(
                weight: row.weight,
                reps: row.reps,
                kind: variant?.weightKind ?? .absolute
            )
        {
            editSet(
                setIndex,
                ofExerciseAt: index,
                field: problem == .missingWeight ? .weight : .reps
            )
            return
        }
        viewModel.toggleCheckOff(exerciseIndex: index, setIndex: setIndex, store: store)
        if !row.isCompleted && viewModel.exercises[index].sets[setIndex].isCompleted {
            hapticSuccessCount += 1
            announce(viewModel.lastAnnouncement)
        }
    }

    private func announce(_ message: String) {
        guard !message.isEmpty else { return }
        AccessibilityNotification.Announcement(message).post()
    }
}
