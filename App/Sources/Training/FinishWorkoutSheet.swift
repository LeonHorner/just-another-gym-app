import SwiftUI

/// Finish workout summary sheet.
/// Discarding logged sets has to be confirmed. The option is omitted once all planned non-skipped working sets are completed.
struct FinishWorkoutSheet: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: ActiveWorkoutViewModel
    let onSave: () -> Void
    let onDiscard: () -> Void

    @State private var isConfirmingDiscard = false

    var body: some View {
        NavigationStack {
            Form {
                Section(String(localized: "Summary")) {
                    LabeledContent(String(localized: "Workout"), value: viewModel.title)
                    LabeledContent(
                        String(localized: "Working sets"),
                        value: "\(viewModel.completedWorkingSetCount)/\(viewModel.totalWorkingSetCount)"
                    )
                    let elapsed = max(0, Int(viewModel.now().timeIntervalSince(viewModel.startedAt)))
                    LabeledContent(String(localized: "Duration"), value: AppFormatting.formatDuration(seconds: elapsed))
                }

                Section {
                    Button {
                        dismiss()
                        onSave()
                    } label: {
                        Text(String(localized: "Save workout"))
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(viewModel.completedSetCount == 0)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))

                    Button {
                        dismiss()
                    } label: {
                        Text(String(localized: "Return to workout"))
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))

                    if !viewModel.allPlannedWorkingSetsCompleted {
                        Button(role: .destructive) {
                            if viewModel.completedSetCount > 0 {
                                isConfirmingDiscard = true
                            } else {
                                discard()
                            }
                        } label: {
                            Text(String(localized: "Discard workout"))
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .listRowBackground(Color.clear)
                    }
                } footer: {
                    if viewModel.completedSetCount == 0 {
                        Text(String(localized: "Log at least one set before saving, or discard this workout."))
                    }
                }
            }
            .navigationTitle(String(localized: "Finish workout"))
            .alert(String(localized: "Discard workout?"), isPresented: $isConfirmingDiscard) {
                Button(String(localized: "Discard"), role: .destructive) { discard() }
                Button(String(localized: "Cancel"), role: .cancel) {}
            } message: {
                Text(String(localized: "\(viewModel.completedSetCount) logged sets will be lost."))
            }
        }
    }

    private func discard() {
        dismiss()
        onDiscard()
    }
}
