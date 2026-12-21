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
                        activeWorkout = ActiveWorkoutViewModel.startPlanDay(
                            day: day,
                            planVersionId: version.id,
                            gymId: gymId,
                            store: store
                        )
                        showWorkoutCover = true
                    },
                    onStartFreeWorkout: { gymId in
                        activeWorkout = ActiveWorkoutViewModel.startFreeWorkout(
                            title: String(localized: "Free workout"),
                            gymId: gymId,
                            store: store
                        )
                        showWorkoutCover = true
                    },
                    onSelectSession: { session in
                        editingSession = session
                    }
                )
            }

            Tab(String(localized: "Plans"), systemImage: "list.clipboard", value: .plans) {
                NavigationStack {
                    ContentUnavailableView(
                        String(localized: "Plans"),
                        systemImage: "list.clipboard",
                        description: Text(String(localized: "Plan editor, version history, and AI exchange will appear here."))
                    )
                    .navigationTitle(String(localized: "Plans"))
                }
            }

            Tab(String(localized: "Statistics"), systemImage: "chart.xyaxis.line", value: .statistics) {
                NavigationStack {
                    ContentUnavailableView(
                        String(localized: "Statistics"),
                        systemImage: "chart.xyaxis.line",
                        description: Text(String(localized: "Volume, progress charts, records, and stagnation flags will appear here."))
                    )
                    .navigationTitle(String(localized: "Statistics"))
                }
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
        .tabViewBottomAccessory {
            if let vm = activeWorkout, !showWorkoutCover {
                Button {
                    showWorkoutCover = true
                } label: {
                    HStack {
                        Image(systemName: "figure.strengthtraining.traditional")
                            .foregroundStyle(.tint)
                        Text(vm.title)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        Spacer()
                        Text("\(vm.completedWorkingSetCount)/\(vm.totalWorkingSetCount)")
                            .font(.caption.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
        }
        .fullScreenCover(isPresented: $showWorkoutCover) {
            if let vm = activeWorkout {
                ActiveWorkoutView(
                    viewModel: vm,
                    onMinimize: {
                        showWorkoutCover = false
                    },
                    onFinished: {
                        showWorkoutCover = false
                        activeWorkout = nil
                    },
                    onDiscarded: {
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
}

#Preview {
    RootTabView()
        .environment(GymStore.makePreviewStore(populated: true))
}
