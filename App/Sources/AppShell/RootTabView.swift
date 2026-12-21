import SwiftUI

/// Tabs exposed by the five-tab root navigation shell.
enum AppTab: Hashable {
    case training
    case plans
    case statistics
    case exercises
    case settings
}

/// Root five-tab iOS 26 navigation shell.
struct RootTabView: View {
    @Environment(GymStore.self) private var store
    @State private var selectedTab: AppTab = .training
    @State private var openCSVImportFromEmpty = false
    @State private var openBackupImportFromEmpty = false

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
