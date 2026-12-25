import SwiftUI

/// Finish workout summary sheet.
/// Discarding logged sets has to be confirmed. The option is omitted while a plan workout is complete.
struct FinishWorkoutSheet: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: ActiveWorkoutViewModel
    let onSave: () -> Void
    let onDiscard: () -> Void

    @State private var isConfirmingDiscard = false

    var body: some View {
        NavigationStack {
            Form {
                Section(String(appLocalized: "Summary")) {
                    LabeledContent(String(appLocalized: "Workout"), value: viewModel.title)
                    LabeledContent(
                        String(appLocalized: "Working sets"),
                        value:
                            "\(viewModel.completedWorkingSetCount)/\(viewModel.totalWorkingSetCount)"
                    )
                    let elapsed = max(
                        0,
                        Int(viewModel.now().timeIntervalSince(viewModel.startedAt))
                    )
                    LabeledContent(
                        String(appLocalized: "Duration"),
                        value: AppFormatting.formatDuration(seconds: elapsed)
                    )
                }

                Section {
                    Button {
                        dismiss()
                        onSave()
                    } label: {
                        Text(String(appLocalized: "Save workout"))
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
                        Text(String(appLocalized: "Return to workout"))
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))

                    if viewModel.canDiscard {
                        Button(role: .destructive) {
                            if viewModel.completedSetCount > 0 {
                                isConfirmingDiscard = true
                            } else {
                                discard()
                            }
                        } label: {
                            Text(String(appLocalized: "Discard workout"))
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .listRowBackground(Color.clear)
                    }
                } footer: {
                    if viewModel.completedSetCount == 0 {
                        Text(
                            String(
                                appLocalized:
                                    "Log at least one set before saving, or discard this workout."
                            )
                        )
                    }
                }
            }
            .navigationTitle(String(appLocalized: "Finish workout"))
            .alert(String(appLocalized: "Discard workout?"), isPresented: $isConfirmingDiscard) {
                Button(String(appLocalized: "Discard"), role: .destructive) { discard() }
                Button(String(appLocalized: "Cancel"), role: .cancel) {}
            } message: {
                Text(
                    String(appLocalized: "\(viewModel.completedSetCount) logged sets will be lost.")
                )
            }
        }
    }

    private func discard() {
        dismiss()
        onDiscard()
    }
}
