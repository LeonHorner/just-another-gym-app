import GymCore
import SwiftUI

/// Workout overview sheet supporting drag-and-drop reorder, jumping to next exercise,
/// superset split/link, substitute, skip, adding exercises, and finishing the workout.
struct DayOverviewSheet: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Bindable var viewModel: ActiveWorkoutViewModel
    /// Called just before the sheet closes when the user wants to finish the workout.
    let onFinish: () -> Void

    @State private var showAddExercise = false
    @State private var substitutingIndex: Int?
    @State private var linkingSourceIndex: Int?

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(viewModel.exercises.enumerated()), id: \.element.id) { index, item in
                    let ex = store.snapshot.exercises.first { $0.id == item.exerciseId }
                    Button {
                        viewModel.selectedExerciseIndex = index
                        dismiss()
                    } label: {
                        HStack(spacing: 10) {
                            Text(viewModel.pillLabel(for: index))
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.tint)
                                .frame(minWidth: 28, alignment: .leading)

                            if let mainImage = store.mainImage(of: item.variantId) {
                                MainImageThumbnail(mainImage: mainImage)
                                    .opacity(item.isSkipped ? 0.5 : 1)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(ex?.name ?? String(appLocalized: "Exercise"))
                                    .font(.body.weight(.medium))
                                    .strikethrough(item.isSkipped)
                                    .foregroundStyle(
                                        item.isSkipped
                                            ? AnyShapeStyle(.secondaryText)
                                            : AnyShapeStyle(.primary)
                                    )
                                let done = item.sets.filter {
                                    $0.type == .working && $0.isCompleted
                                }.count
                                let total = item.sets.filter { $0.type == .working }.count
                                let progress = String(appLocalized: "\(done)/\(total) sets")
                                Text(
                                    store.variantLabel(id: item.variantId).map {
                                        "\($0) · \(progress)"
                                    } ?? progress
                                )
                                .font(.caption)
                                .foregroundStyle(.secondaryText)
                            }

                            Spacer()

                            if index == viewModel.selectedExerciseIndex {
                                Text(String(appLocalized: "Current"))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tint)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            viewModel.removeExercise(at: index)
                        } label: {
                            Label(String(appLocalized: "Remove"), systemImage: "trash")
                        }

                        Button {
                            viewModel.toggleSkip(exerciseIndex: index)
                        } label: {
                            Label(
                                item.isSkipped
                                    ? String(appLocalized: "Restore")
                                    : String(appLocalized: "Skip"),
                                systemImage: item.isSkipped ? "arrow.uturn.backward" : "forward.end"
                            )
                        }
                        .tint(.orange)

                        Button {
                            substitutingIndex = index
                        } label: {
                            Label(
                                String(appLocalized: "Swap"),
                                systemImage: "arrow.triangle.2.circlepath"
                            )
                        }
                        .tint(.blue)
                    }
                    .swipeActions(edge: .leading) {
                        if item.supersetGroup != nil {
                            Button {
                                viewModel.splitSuperset(exerciseIndex: index)
                            } label: {
                                Label(
                                    String(appLocalized: "Split"),
                                    systemImage: "link.badge.minus"
                                )
                            }
                            .tint(.gray)
                        } else if viewModel.exercises.count >= 2 {
                            Button {
                                linkingSourceIndex = index
                            } label: {
                                Label(String(appLocalized: "Superset"), systemImage: "link")
                            }
                            .tint(.blue)
                        }
                    }
                }
                .onDelete { offsets in
                    for index in offsets.sorted(by: >) {
                        viewModel.removeExercise(at: index)
                    }
                }
                .onMove { source, destination in
                    viewModel.moveExercises(from: source, to: destination)
                }

                Button {
                    showAddExercise = true
                } label: {
                    Label(String(appLocalized: "Add exercise"), systemImage: "plus.circle")
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 0) {
                    if viewModel.undoRemovedExercise != nil {
                        UndoBanner(message: String(appLocalized: "Exercise removed")) {
                            viewModel.restoreRemovedExercise()
                        } onDismiss: {
                            viewModel.dismissUndo()
                        }
                    }
                    finishBar
                }
            }
            .navigationTitle(String(appLocalized: "Workout overview"))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    EditButton()
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(appLocalized: "Done")) { dismiss() }
                }
            }
            .sheet(isPresented: $showAddExercise) {
                AddExerciseSheet(gymId: viewModel.gymId) { exId in
                    viewModel.addExercise(exerciseId: exId, store: store)
                }
            }
            .sheet(
                item: Binding(
                    get: { substitutingIndex.map(IndexWrapper.init) },
                    set: { if $0 == nil { substitutingIndex = nil } }
                )
            ) { wrapper in
                AddExerciseSheet(
                    gymId: viewModel.gymId,
                    substituting: store.snapshot.exercises.first {
                        $0.id == viewModel.exercises[wrapper.index].exerciseId
                    }
                ) { exId in
                    viewModel.substituteExercise(at: wrapper.index, with: exId, store: store)
                    substitutingIndex = nil
                }
            }
            .sheet(
                item: Binding(
                    get: { linkingSourceIndex.map(IndexWrapper.init) },
                    set: { if $0 == nil { linkingSourceIndex = nil } }
                )
            ) { wrapper in
                LinkSupersetSheet(viewModel: viewModel, sourceIndex: wrapper.index)
            }
        }
    }

    private var finishBar: some View {
        Button {
            onFinish()
            dismiss()
        } label: {
            Label(String(appLocalized: "Finish workout"), systemImage: "flag")
                .font(.subheadline.weight(.bold))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.bordered)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(.secondarySystemGroupedBackground))
        .overlay(alignment: .top) {
            Divider()
        }
    }
}

private struct IndexWrapper: Identifiable {
    let index: Int
    var id: Int { index }
}
