import GymCore
import SwiftUI

/// Shows the rest of an exercise in the running workout. Tapping changes it.
struct ExerciseRestButton: View {
    let seconds: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(
                String(appLocalized: "Rest \(AppFormatting.formatCountdown(seconds: seconds))"),
                systemImage: "timer"
            )
            .font(.subheadline.weight(.semibold))
            .monospacedDigit()
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityHint(String(appLocalized: "Changes the rest for this workout"))
    }
}

/// Changes the rest of an exercise for the running workout only.
struct ExerciseRestSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let exerciseName: String
    let onSave: (Int) -> Void
    @State private var seconds: Int
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 300

    private static let presets = [60, 90, 120, 150, 180]

    init(exerciseName: String, seconds: Int, onSave: @escaping (Int) -> Void) {
        self.exerciseName = exerciseName
        self.onSave = onSave
        _seconds = State(initialValue: seconds)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Self.presets, id: \.self) { preset in
                                let isSelected = seconds == preset
                                Button(AppFormatting.formatCountdown(seconds: preset)) {
                                    seconds = preset
                                }
                                .buttonStyle(.bordered)
                                .tint(isSelected ? .accentColor : .gray)
                                .monospacedDigit()
                                .accessibilityAddTraits(isSelected ? .isSelected : [])
                            }
                        }
                    }
                    .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                    .frame(minHeight: 44)
                    RestStepper(seconds: $seconds)
                } header: {
                    Text(exerciseName)
                } footer: {
                    Text(
                        String(
                            appLocalized:
                                "Applies from the next rest and only to this workout. Plan and exercise stay as they are."
                        )
                    )
                    .foregroundStyle(.secondaryText)
                }
            }
            .navigationTitle(String(appLocalized: "Rest"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(appLocalized: "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(appLocalized: "Done")) {
                        onSave(seconds)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.height(height)])
        // The default of the smaller size is see-through and hard to read over the screen behind it.
        .presentationBackground(Color(.systemGroupedBackground))
    }
}

#Preview {
    ExerciseRestSheet(exerciseName: "Bench Press", seconds: 150) { _ in }
}
