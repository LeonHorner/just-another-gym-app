import GymCore
import SwiftUI

/// Simple gym management screen — adding a gym asks only for its name with zero upfront assignment.
struct GymsManagementView: View {
    @Environment(GymStore.self) private var store
    @State private var showAddAlert = false
    @State private var gymName = ""
    @State private var gymToDelete: Gym?
    /// Gym that was just added and whose machines are chosen next.
    @State private var newGym: Gym?

    var body: some View {
        List {
            if store.snapshot.gyms.isEmpty {
                ContentUnavailableView(
                    String(appLocalized: "No gyms yet"),
                    systemImage: "building.2",
                    description: Text(
                        String(
                            appLocalized:
                                "Add a gym name anytime. You can assign machines right inside your workout."
                        )
                    )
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
                                    .foregroundStyle(.secondaryText)
                            }
                            Spacer()
                            if store.lastSelectedGymId == gym.id {
                                Text(String(appLocalized: "Default"))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tint)
                            } else if gym.isInactive {
                                Text(String(appLocalized: "Inactive"))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondaryText)
                            }
                        }
                        .frame(minHeight: 44)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        // Without the destructive role the row stays in place until the deletion is confirmed.
                        Button {
                            gymToDelete = gym
                        } label: {
                            Label(String(appLocalized: "Delete"), systemImage: "trash")
                        }
                        .tint(.red)
                    }
                    // On the row, because the dialog points at the view it is attached to.
                    .confirmationDialog(
                        String(appLocalized: "Delete this gym?"),
                        isPresented: Binding(
                            get: { gymToDelete?.id == gym.id },
                            set: { if !$0 { gymToDelete = nil } }
                        ),
                        titleVisibility: .visible
                    ) {
                        Button(String(appLocalized: "Delete gym"), role: .destructive) {
                            store.deleteGym(id: gym.id)
                        }
                        Button(String(appLocalized: "Cancel"), role: .cancel) {}
                    } message: {
                        Text(
                            String(
                                appLocalized:
                                    "The gym will be permanently removed. Workouts and exercise variants stay intact."
                            )
                        )
                    }
                }
            }
        }
        .navigationTitle(String(appLocalized: "Gyms"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    gymName = ""
                    showAddAlert = true
                } label: {
                    Label(String(appLocalized: "New gym"), systemImage: "plus")
                }
            }
        }
        .sheet(item: $newGym) { gym in
            GymVariantsSheet(gymId: gym.id)
        }
        .alert(String(appLocalized: "New gym"), isPresented: $showAddAlert) {
            TextField(String(appLocalized: "Gym name"), text: $gymName)
            Button(String(appLocalized: "Cancel"), role: .cancel) { gymName = "" }
            Button(String(appLocalized: "Add")) {
                newGym = store.addGym(name: gymName, selectAsCurrent: true)
                gymName = ""
            }
            .disabled(gymName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } message: {
            Text(
                String(
                    appLocalized:
                        "Enter a name. You can choose the machines next or later inside your workout."
                )
            )
        }
    }
}
