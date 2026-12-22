import GymCore
import SwiftUI

/// Simple gym management screen — adding a gym asks only for its name with zero upfront assignment.
struct GymsManagementView: View {
    @Environment(GymStore.self) private var store
    @State private var showAddAlert = false
    @State private var gymName = ""
    @State private var gymToDelete: Gym?

    var body: some View {
        List {
            if store.snapshot.gyms.isEmpty {
                ContentUnavailableView(
                    String(localized: "No gyms yet"),
                    systemImage: "building.2",
                    description: Text(String(localized: "Add a gym name anytime. You can assign machines right inside your workout."))
                )
            } else {
                ForEach(store.snapshot.gyms) { gym in
                    let count = store.snapshot.variants.filter { $0.isAvailable(in: gym.id) }.count
                    NavigationLink {
                        GymDetailView(gymId: gym.id)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(gym.name)
                                    .font(.body.weight(.medium))
                                Text(AppFormatting.formatAvailableVariantCount(count))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if store.lastSelectedGymId == gym.id {
                                Text(String(localized: "Default"))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tint)
                            }
                        }
                        .frame(minHeight: 44)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        // Without the destructive role the row stays in place until the deletion is confirmed.
                        Button {
                            gymToDelete = gym
                        } label: {
                            Label(String(localized: "Delete"), systemImage: "trash")
                        }
                        .tint(.red)
                    }
                }
            }
        }
        .navigationTitle(String(localized: "Gyms"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    gymName = ""
                    showAddAlert = true
                } label: {
                    Label(String(localized: "New gym"), systemImage: "plus")
                }
            }
        }
        .confirmationDialog(
            String(localized: "Delete this gym?"),
            isPresented: Binding(
                get: { gymToDelete != nil },
                set: { if !$0 { gymToDelete = nil } }
            ),
            titleVisibility: .visible,
            presenting: gymToDelete
        ) { target in
            Button(String(localized: "Delete gym"), role: .destructive) {
                store.deleteGym(id: target.id)
            }
            Button(String(localized: "Cancel"), role: .cancel) {}
        } message: { _ in
            Text(String(localized: "The gym will be permanently removed. Workouts and exercise variants stay intact."))
        }
        .alert(String(localized: "New gym"), isPresented: $showAddAlert) {
            TextField(String(localized: "Gym name"), text: $gymName)
            Button(String(localized: "Cancel"), role: .cancel) { gymName = "" }
            Button(String(localized: "Add")) {
                store.addGym(name: gymName, selectAsCurrent: true)
                gymName = ""
            }
            .disabled(gymName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } message: {
            Text(String(localized: "Enter a name. You can assign machines right inside your workout."))
        }
    }
}
