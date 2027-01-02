import GymCore
import SwiftUI

/// Tabs exposed by the five-tab root navigation shell.
enum AppTab: Hashable {
    case training
    case plans
    case statistics
    case exercises
    case settings
}

/// Pending start request held while asking the user whether to replace an active workout.
private enum PendingWorkoutStart {
    case planDay(PlanVersion, TrainingDay, UUID?)
    case free(UUID?)
    case planned(PlannedWorkout, UUID?)
}

/// Start of a day that was already trained or skipped, held while telling the user what it means for the cycle.
private struct DayRestartRequest {
    let start: PendingWorkoutStart
    let dayName: String
    let title: String
    let message: String
}

/// Root five-tab iOS 26 navigation shell hosting the active workout fullScreenCover
/// and persistent `.tabViewBottomAccessory` mini-bar when minimized.
struct RootTabView: View {
    @Environment(GymStore.self) private var store
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.scenePhase) private var scenePhase
    private let draftStore = ActiveWorkoutDraftStore()
    @State private var selectedTab: AppTab = .training
    @State private var openBackupImportFromEmpty = false
    @State private var openCreatePlanFromEmpty = false
    @State private var plansSection: PlansSection = .trainingPlan

    @State private var activeWorkout: ActiveWorkoutViewModel?
    @State private var restTimer = RestTimerController()
    @State private var showWorkoutCover = false
    @State private var completedWorkout: CompletedWorkout?
    @State private var pendingWorkoutStart: PendingWorkoutStart?
    @State private var dayRestart: DayRestartRequest?
    @State private var editingSession: WorkoutSession?
    @State private var didRestoreDraft = false

    private var replaceWorkoutMessage: String {
        var parts = [
            String(
                appLocalized:
                    "You already have an active workout. Resume it or replace it with a new one?"
            )
        ]
        if let count = activeWorkout?.completedSetCount, count > 0 {
            parts.append(String(appLocalized: "\(count) logged sets will be lost."))
        }
        if let pendingWorkoutStart, let restart = dayRestartRequest(for: pendingWorkoutStart) {
            parts.append(restart.message)
        }
        return parts.joined(separator: "\n\n")
    }

    var body: some View {
        @Bindable var bindableStore = store
        TabView(selection: $selectedTab) {
            Tab(
                String(appLocalized: "Training"),
                systemImage: "figure.strengthtraining.traditional",
                value: .training
            ) {
                HomeView(
                    activeWorkoutTitle: activeWorkout?.title,
                    onResumeWorkout: {
                        showWorkoutCover = true
                    },
                    onOpenPlans: {
                        selectedTab = .plans
                        plansSection = .trainingPlan
                        openCreatePlanFromEmpty = true
                    },
                    onOpenPlannedWorkouts: {
                        plansSection = .singleWorkouts
                        selectedTab = .plans
                    },
                    onOpenBackupImport: {
                        selectedTab = .settings
                        openBackupImportFromEmpty = true
                    },
                    onStartPlanDay: { version, day, gymId in
                        requestStart(.planDay(version, day, gymId))
                    },
                    onStartFreeWorkout: { gymId in
                        requestStart(.free(gymId))
                    },
                    onSelectSession: { session in
                        editingSession = session
                    }
                )
            }

            Tab(String(appLocalized: "Plans"), systemImage: "list.clipboard", value: .plans) {
                PlansView(
                    openCreatePlanTrigger: $openCreatePlanFromEmpty,
                    section: $plansSection
                )
            }

            Tab(
                String(appLocalized: "Statistics"),
                systemImage: "chart.xyaxis.line",
                value: .statistics
            ) {
                StatisticsView()
            }

            Tab(String(appLocalized: "Exercises"), systemImage: "dumbbell", value: .exercises) {
                ExerciseLibraryView()
            }

            Tab(String(appLocalized: "Settings"), systemImage: "gearshape", value: .settings) {
                SettingsView(openBackupImportTrigger: $openBackupImportFromEmpty)
            }
        }
        .environment(\.isWorkoutRunning, activeWorkout != nil)
        .environment(\.runningTrainingDayId, activeWorkout?.trainingDayId)
        .environment(\.runningPlannedWorkoutId, activeWorkout?.plannedWorkoutId)
        .environment(\.startPlannedWorkout) { workout in
            requestStart(.planned(workout, workout.gymId ?? store.lastSelectedGymId))
        }
        .modifier(
            ConditionalTabBottomAccessory(isEnabled: activeWorkout != nil && !showWorkoutCover) {
                if let vm = activeWorkout {
                    MinimizedWorkoutAccessoryView(
                        vm: vm,
                        restTimer: restTimer,
                        subtitle: minimizedWorkoutSubtitle(vm: vm),
                        onOpen: {
                            showWorkoutCover = true
                        }
                    )
                }
            }
        )
        .fullScreenCover(
            isPresented: $showWorkoutCover,
            onDismiss: { completedWorkout = nil }
        ) {
            if let completedWorkout {
                WorkoutCompleteView(workout: completedWorkout) {
                    selectedTab = .training
                    showWorkoutCover = false
                }
            } else if let vm = activeWorkout {
                ActiveWorkoutView(
                    viewModel: vm,
                    restTimer: restTimer,
                    onMinimize: {
                        showWorkoutCover = false
                    },
                    onFinished: { session in
                        clearLiveActivityBridge()
                        clearActiveWorkoutPersistence()
                        restTimer.endWorkoutLiveActivity()
                        completedWorkout = CompletedWorkout(
                            session: session,
                            title: vm.title,
                            store: store
                        )
                        activeWorkout = nil
                    },
                    onDiscarded: {
                        clearLiveActivityBridge()
                        clearActiveWorkoutPersistence()
                        restTimer.endWorkoutLiveActivity()
                        showWorkoutCover = false
                        activeWorkout = nil
                    }
                )
            }
        }
        .sheet(item: $editingSession) { session in
            NavigationStack {
                SessionEditorView(session: session)
            }
        }
        .alert(
            String(appLocalized: "Workout in progress"),
            isPresented: Binding(
                get: { pendingWorkoutStart != nil },
                set: { if !$0 { pendingWorkoutStart = nil } }
            )
        ) {
            Button(String(appLocalized: "Resume current workout")) {
                pendingWorkoutStart = nil
                showWorkoutCover = true
            }
            Button(String(appLocalized: "Discard and start new"), role: .destructive) {
                if let request = pendingWorkoutStart {
                    pendingWorkoutStart = nil
                    clearLiveActivityBridge()
                    clearActiveWorkoutPersistence()
                    restTimer.endWorkoutLiveActivity()
                    launchWorkout(request)
                }
            }
            Button(String(appLocalized: "Cancel"), role: .cancel) {
                pendingWorkoutStart = nil
            }
        } message: {
            Text(replaceWorkoutMessage)
        }
        .alert(
            dayRestart?.title ?? "",
            isPresented: Binding(
                get: { dayRestart != nil },
                set: { if !$0 { dayRestart = nil } }
            ),
            presenting: dayRestart
        ) { restart in
            Button(String(appLocalized: "Start \(restart.dayName)")) {
                dayRestart = nil
                launchWorkout(restart.start)
            }
            Button(String(appLocalized: "Cancel"), role: .cancel) {
                dayRestart = nil
            }
        } message: { restart in
            Text(restart.message)
        }
        .alert(
            String(appLocalized: "Something went wrong"),
            isPresented: Binding(
                get: { store.lastError != nil },
                set: { if !$0 { bindableStore.clearError() } }
            )
        ) {
            Button(String(appLocalized: "OK"), role: .cancel) {
                store.clearError()
            }
        } message: {
            Text(store.lastError ?? "")
        }
        .onAppear {
            guard !didRestoreDraft else { return }
            didRestoreDraft = true
            restoreActiveWorkoutIfNeeded()
        }
        .onChange(of: store.dataResetCount) { _, _ in
            clearLiveActivityBridge()
            clearActiveWorkoutPersistence()
            restTimer.endWorkoutLiveActivity()
            showWorkoutCover = false
            activeWorkout = nil
            pendingWorkoutStart = nil
            dayRestart = nil
            editingSession = nil
        }
        .onChange(of: preferences.language) { _, _ in
            applyLanguageChange()
        }
        .onChange(of: preferences.restNotification) { _, settings in
            restTimer.applyNotificationSettings(settings)
        }
        .onChange(of: store.suggestsWeights) { _, _ in
            activeWorkout?.applySuggestionSetting(store: store)
        }
        .onChange(of: store.progressionOptions) { _, _ in
            activeWorkout?.applySuggestionSetting(store: store)
        }
        .onChange(of: activeWorkout?.stateRevision) { _, _ in
            if let vm = activeWorkout {
                syncLiveActivity(for: vm)
                restTimer.updateNextExercise(vm.currentLiveActivitySnapshot(store: store))
                persistActiveDraft()
            }
        }
        .onChange(of: restTimer.finishedAnnouncementCount) { _, _ in
            guard scenePhase == .active else { return }
            RestFinishedHaptics.play()
            AccessibilityNotification.Announcement(String(appLocalized: "Rest finished")).post()
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .active:
                restTimer.evaluateTick()
            case .inactive, .background:
                persistActiveDraft()
            @unknown default:
                break
            }
        }
    }

    /// Updates everything that was written in the previous language; views follow on their own.
    private func applyLanguageChange() {
        let renamedExercises = store.localizeStandardExercises(
            useGerman: AppFormatting.currentLanguageIsGerman()
        )
        guard let vm = activeWorkout else { return }
        vm.applyLanguageChange()
        restTimer.applyLanguageChange(
            sessionId: vm.sessionId,
            snapshot: vm.currentLiveActivitySnapshot(store: store),
            renamedExercises: renamedExercises
        )
        persistActiveDraft()
    }

    private func requestStart(_ request: PendingWorkoutStart) {
        if activeWorkout != nil {
            pendingWorkoutStart = request
        } else if let restart = dayRestartRequest(for: request) {
            dayRestart = restart
        } else {
            launchWorkout(request)
        }
    }

    private func dayRestartRequest(for request: PendingWorkoutStart) -> DayRestartRequest? {
        guard
            case .planDay(_, let day, _) = request,
            let cycle = store.activePlan.flatMap({ store.cycleStatus(of: $0) }),
            let restart = cycle.restart(ofDay: day.id)
        else { return nil }
        return DayRestartRequest(
            start: request,
            dayName: day.name,
            title: AppFormatting.restartTitle(restart, dayName: day.name),
            message: AppFormatting.restartMessage(restart, cycleNumber: cycle.number)
        )
    }

    private func launchWorkout(_ request: PendingWorkoutStart) {
        let vm: ActiveWorkoutViewModel
        switch request {
        case .planDay(let version, let day, let gymId):
            vm = ActiveWorkoutViewModel.startPlanDay(
                day: day,
                planVersionId: version.id,
                gymId: gymId,
                store: store
            )
        case .free(let gymId):
            vm = ActiveWorkoutViewModel.startFreeWorkout(
                gymId: gymId,
                store: store
            )
        case .planned(let workout, let gymId):
            vm = ActiveWorkoutViewModel.startPlannedWorkout(workout, gymId: gymId, store: store)
        }
        attachRestTimerAndLiveActivity(to: vm)
        activeWorkout = vm
        syncLiveActivity(for: vm)
        persistActiveDraft()
        showWorkoutCover = true
    }

    private func restoreActiveWorkoutIfNeeded() {
        guard activeWorkout == nil else { return }
        guard let draft = draftStore.load() else {
            // Removes a Live Activity left over from a session that no longer exists.
            restTimer.endWorkoutLiveActivity()
            return
        }
        let vm = ActiveWorkoutViewModel.restore(from: draft, now: store.now)
        restTimer.restorePersistedState(draft.restTimerState, sessionId: vm.sessionId)
        attachRestTimerAndLiveActivity(to: vm)
        activeWorkout = vm
        syncLiveActivity(for: vm)
        persistActiveDraft()
        showWorkoutCover = true
    }

    private func persistActiveDraft() {
        guard let vm = activeWorkout else { return }
        draftStore.save(vm.makeDraft(restTimerState: restTimer.state))
    }

    private func clearActiveWorkoutPersistence() {
        restTimer.onStateChanged = nil
        draftStore.clear()
    }

    private func attachRestTimerAndLiveActivity(to vm: ActiveWorkoutViewModel) {
        restTimer.onStateChanged = { [weak vm] _ in
            guard vm != nil else { return }
            persistActiveDraft()
        }

        vm.onSetRestEvent = { event in
            // Refresh snapshot before starting/cancelling rest so the Live Activity reflects the next set immediately.
            syncLiveActivity(for: vm)
            restTimer.handleSetRestEvent(
                sessionId: vm.sessionId,
                event: event,
                hasRequestedPermission: store.hasRequestedNotificationPermission,
                onMarkPermissionRequested: { store.markNotificationPermissionRequested() }
            )
        }

        LiveActivityActionBridge.onExtendRest = { [weak vm] seconds in
            guard let vm else { return }
            restTimer.adjust(by: seconds, sessionId: vm.sessionId)
            persistActiveDraft()
        }
        LiveActivityActionBridge.onSkipRest = { [weak vm] in
            guard let vm else { return }
            restTimer.cancelAndDismiss()
            syncLiveActivity(for: vm)
            persistActiveDraft()
        }
        LiveActivityActionBridge.onCheckOffCurrentSet = { [weak vm] in
            guard let vm else { return }
            _ = vm.checkOffCurrentSetFromLiveActivity(store: store)
            syncLiveActivity(for: vm)
            persistActiveDraft()
        }
        LiveActivityActionBridge.onUseSuggestion = { [weak vm] in
            guard let vm else { return }
            vm.useSuggestionFromLiveActivity(store: store)
            syncLiveActivity(for: vm)
            persistActiveDraft()
        }
    }

    private func syncLiveActivity(for vm: ActiveWorkoutViewModel) {
        let snapshot = vm.currentLiveActivitySnapshot(store: store)
        restTimer.syncWorkoutLiveActivity(sessionId: vm.sessionId, snapshot: snapshot)
    }

    private func clearLiveActivityBridge() {
        LiveActivityActionBridge.onExtendRest = nil
        LiveActivityActionBridge.onSkipRest = nil
        LiveActivityActionBridge.onCheckOffCurrentSet = nil
        LiveActivityActionBridge.onUseSuggestion = nil
    }

    private func minimizedWorkoutSubtitle(vm: ActiveWorkoutViewModel) -> String {
        var parts: [String] = []
        if let gymId = vm.gymId, let gym = store.snapshot.gyms.first(where: { $0.id == gymId }) {
            parts.append(gym.name)
        }
        if let current = vm.currentExercise,
            let ex = store.snapshot.exercises.first(where: { $0.id == current.exerciseId })
        {
            parts.append(ex.name)
            if let variantLabel = store.variantLabel(id: current.variantId) {
                parts.append(variantLabel)
            }
        }
        return parts.joined(separator: " · ")
    }
}

/// Conditionally enables the iOS 26.1+ `tabViewBottomAccessory(isEnabled:content:)` API
/// so no empty glass pill floats above the tab bar when no workout is minimized.
private struct ConditionalTabBottomAccessory<Accessory: View>: ViewModifier {
    let isEnabled: Bool
    @ViewBuilder let accessory: () -> Accessory

    func body(content: Content) -> some View {
        if #available(iOS 26.1, *) {
            content.tabViewBottomAccessory(isEnabled: isEnabled) {
                accessory()
            }
        } else {
            content.tabViewBottomAccessory {
                if isEnabled {
                    accessory()
                }
            }
        }
    }
}

#Preview {
    RootTabView()
        .environment(GymStore.makePreviewStore(populated: true))
        .environment(AppPreferences())
}
