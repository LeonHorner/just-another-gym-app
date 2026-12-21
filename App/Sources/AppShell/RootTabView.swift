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

/// Root five-tab iOS 26 navigation shell hosting the active workout fullScreenCover
/// and persistent `.tabViewBottomAccessory` mini-bar when minimized.
struct RootTabView: View {
    @Environment(GymStore.self) private var store
    @State private var selectedTab: AppTab = .training
    @State private var openCSVImportFromEmpty = false
    @State private var openBackupImportFromEmpty = false

    @State private var activeWorkout: ActiveWorkoutViewModel?
    @State private var restTimer = RestTimerController()
    @State private var showWorkoutCover = false
    @State private var editingSession: WorkoutSession?

    var body: some View {
        @Bindable var bindableStore = store
        TabView(selection: $selectedTab) {
            Tab(String(localized: "Training"), systemImage: "figure.strengthtraining.traditional", value: .training) {
                HomeView(
                    onOpenPlans: { selectedTab = .plans },
                    onOpenCSVImport: {
                        selectedTab = .settings
                        openCSVImportFromEmpty = true
                    },
                    onOpenBackupImport: {
                        selectedTab = .settings
                        openBackupImportFromEmpty = true
                    },
                    onStartPlanDay: { version, day, gymId in
                        let vm = ActiveWorkoutViewModel.startPlanDay(
                            day: day,
                            planVersionId: version.id,
                            gymId: gymId,
                            store: store
                        )
                        attachRestTimer(to: vm)
                        activeWorkout = vm
                        showWorkoutCover = true
                    },
                    onStartFreeWorkout: { gymId in
                        let vm = ActiveWorkoutViewModel.startFreeWorkout(
                            title: String(localized: "Free workout"),
                            gymId: gymId,
                            store: store
                        )
                        attachRestTimer(to: vm)
                        activeWorkout = vm
                        showWorkoutCover = true
                    },
                    onSelectSession: { session in
                        editingSession = session
                    }
                )
            }

            Tab(String(localized: "Plans"), systemImage: "list.clipboard", value: .plans) {
                PlansView()
            }

            Tab(String(localized: "Statistics"), systemImage: "chart.xyaxis.line", value: .statistics) {
                StatisticsView()
            }

            Tab(String(localized: "Exercises"), systemImage: "dumbbell", value: .exercises) {
                ExerciseLibraryView()
            }

            Tab(String(localized: "Settings"), systemImage: "gearshape", value: .settings) {
                SettingsView(
                    openCSVImportTrigger: $openCSVImportFromEmpty,
                    openBackupImportTrigger: $openBackupImportFromEmpty
                )
            }
        }
        .modifier(
            ConditionalTabBottomAccessory(isEnabled: activeWorkout != nil && !showWorkoutCover) {
                if let vm = activeWorkout {
                    minimizedWorkoutAccessory(vm: vm)
                }
            }
        )
        .fullScreenCover(isPresented: $showWorkoutCover) {
            if let vm = activeWorkout {
                ActiveWorkoutView(
                    viewModel: vm,
                    restTimer: restTimer,
                    onMinimize: {
                        showWorkoutCover = false
                    },
                    onFinished: {
                        restTimer.cancelAndDismiss()
                        showWorkoutCover = false
                        activeWorkout = nil
                    },
                    onDiscarded: {
                        restTimer.cancelAndDismiss()
                        showWorkoutCover = false
                        activeWorkout = nil
                    }
                )
            }
        }
        .sheet(item: $editingSession) { session in
            SessionEditorView(session: session)
        }
        .alert(
            String(localized: "Something went wrong"),
            isPresented: Binding(
                get: { store.lastError != nil },
                set: { if !$0 { bindableStore.clearError() } }
            )
        ) {
            Button(String(localized: "OK"), role: .cancel) {
                store.clearError()
            }
        } message: {
            Text(store.lastError ?? "")
        }
    }

    private func attachRestTimer(to vm: ActiveWorkoutViewModel) {
        vm.onWorkingSetRestEvent = { event in
            restTimer.handleWorkingSetEvent(
                sessionId: vm.sessionId,
                event: event,
                hasRequestedPermission: store.hasRequestedNotificationPermission,
                onMarkPermissionRequested: { store.markNotificationPermissionRequested() }
            )
        }
    }

    private func minimizedWorkoutAccessory(vm: ActiveWorkoutViewModel) -> some View {
        let subtitle = minimizedWorkoutSubtitle(vm: vm)
        return Button {
            showWorkoutCover = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Color.accentColor))

                VStack(alignment: .leading, spacing: 1) {
                    Text(vm.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)
                miniBarTrailingBadge(vm: vm)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Resume \(vm.title)"))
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
        }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private func miniBarTrailingBadge(vm: ActiveWorkoutViewModel) -> some View {
        switch restTimer.state {
        case .running:
            HStack(spacing: 4) {
                Image(systemName: "timer")
                Text(AppFormatting.formatCountdown(seconds: restTimer.remainingSeconds))
                    .monospacedDigit()
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(.tint)
        case .finished:
            Text(String(localized: "Rest finished"))
                .font(.caption.weight(.bold))
                .foregroundStyle(.green)
        case .idle:
            HStack(spacing: 4) {
                Image(systemName: "play.fill")
                    .font(.caption2)
                Text("\(vm.completedWorkingSetCount)/\(vm.totalWorkingSetCount)")
                    .monospacedDigit()
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.accentColor))
        }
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
}
