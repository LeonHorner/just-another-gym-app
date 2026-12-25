import SwiftUI

/// Picks a partner exercise in the current session to form a session-level superset
/// without modifying the saved training plan.
struct LinkSupersetSheet: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Bindable var viewModel: ActiveWorkoutViewModel
    let sourceIndex: Int

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(
                        String(
                            appLocalized:
                                "Paired exercises move next to each other, alternate without rest after A and share rest after B. Your saved plan stays unchanged."
                        )
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
                }

                ForEach(Array(viewModel.exercises.enumerated()), id: \.element.id) { idx, item in
                    if idx != sourceIndex {
                        let name =
                            store.snapshot.exercises.first { $0.id == item.exerciseId }?.name
                            ?? String(appLocalized: "Exercise")
                        Button {
                            viewModel.linkSuperset(indexA: sourceIndex, indexB: idx)
                            dismiss()
                        } label: {
                            HStack {
                                Text("\(viewModel.pillLabel(for: idx)). \(name)")
                                    .foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: "link")
                                    .foregroundStyle(.tint)
                            }
                            .frame(minHeight: 44)
                        }
                    }
                }
            }
            .navigationTitle(String(appLocalized: "Link superset"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(appLocalized: "Cancel")) { dismiss() }
                }
            }
        }
    }
}
