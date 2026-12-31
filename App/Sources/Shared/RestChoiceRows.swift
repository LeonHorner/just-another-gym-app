import SwiftUI

/// Chooses between an inherited rest and an own one, which is then set in steps.
struct RestChoiceRows: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Names where the rest comes from without an own one, including its value.
    let inheritedLabel: String
    let inheritedSeconds: Int
    /// The own rest; nil follows the inherited one.
    @Binding var seconds: Int?

    var body: some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 8))
        layout {
            Text(String(appLocalized: "Rest"))
                .font(.subheadline)
                .foregroundStyle(.secondaryText)
            if !dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: 0)
            }
            choice(inheritedLabel, isSelected: seconds == nil) { seconds = nil }
            choice(String(appLocalized: "Custom"), isSelected: seconds != nil) {
                if seconds == nil { seconds = inheritedSeconds }
            }
        }
        .frame(minHeight: 44)

        if let own = seconds {
            RestStepper(seconds: Binding(get: { own }, set: { seconds = $0 }))
        }
    }

    private func choice(_ title: String, isSelected: Bool, action: @escaping () -> Void)
        -> some View
    {
        Button(title, action: action)
            .buttonStyle(.bordered)
            .tint(isSelected ? .accentColor : .gray)
            .controlSize(.small)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Sets a rest in steps of 15 seconds.
struct RestStepper: View {
    @Binding var seconds: Int

    var body: some View {
        Stepper(
            String(appLocalized: "Rest: \(seconds) s"),
            value: $seconds,
            in: 0...600,
            step: 15
        )
        .font(.subheadline)
        .frame(minHeight: 44)
    }
}
