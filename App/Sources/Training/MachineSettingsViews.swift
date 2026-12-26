import GymCore
import SwiftUI

/// Shows the machine settings of a variant, or offers to add them. Tapping edits them.
struct MachineSettingsRow: View {
    let settings: String
    let onEdit: () -> Void

    var body: some View {
        Button(action: onEdit) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "slider.horizontal.3")
                    .foregroundStyle(settings.isEmpty ? Color.accentColor : Color.secondaryText)
                if settings.isEmpty {
                    Text(String(appLocalized: "Add machine setting"))
                        .fontWeight(.semibold)
                        .foregroundStyle(.tint)
                } else {
                    Text(settings)
                        .foregroundStyle(.primary)
                    Image(systemName: "pencil")
                        .foregroundStyle(.tint)
                }
            }
            .font(.subheadline)
            .multilineTextAlignment(.leading)
            // A larger tap area without more space between the lines.
            .padding(.vertical, 12)
            .contentShape(Rectangle())
            .padding(.vertical, -12)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            settings.isEmpty
                ? String(appLocalized: "Add machine setting")
                : String(appLocalized: "Edit machine settings")
        )
        .accessibilityValue(settings)
    }
}

/// Edits the machine settings of a variant without leaving the workout.
struct MachineSettingsSheet: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let variant: Variant
    let exerciseName: String?
    @State private var settings: String
    @FocusState private var isFocused: Bool
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 260

    init(variant: Variant, exerciseName: String?) {
        self.variant = variant
        self.exerciseName = exerciseName
        _settings = State(initialValue: variant.settings)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(
                        String(appLocalized: "Seat height, handle, pin, cue"),
                        text: $settings,
                        axis: .vertical
                    )
                    .lineLimit(1...5)
                    .focused($isFocused)
                    .accessibilityLabel(String(appLocalized: "Machine settings"))
                } header: {
                    Text(String(appLocalized: "Machine settings"))
                } footer: {
                    Text(String(appLocalized: "Saved for this and your next workouts."))
                }
            }
            // The German word for machine settings does not fit between the buttons.
            .navigationTitle(
                exerciseName ?? AppFormatting.localizedEquipment(variant.equipment)
            )
            .navigationBarTitleDisplayMode(.inline)
            .confirmsDiscardingChanges(settings != variant.settings) { dismiss() }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(appLocalized: "Save")) {
                        if settings != variant.settings {
                            store.saveSettings(settings, ofVariant: variant.id)
                        }
                        dismiss()
                    }
                }
            }
            .onAppear { isFocused = true }
        }
        .presentationDetents(
            // With a second size the keyboard would expand the sheet to it.
            dynamicTypeSize.isAccessibilitySize ? [.large] : [.height(height)]
        )
        // The default of the smaller size is see-through and hard to read over the screen behind it.
        .presentationBackground(Color(.systemGroupedBackground))
    }
}
