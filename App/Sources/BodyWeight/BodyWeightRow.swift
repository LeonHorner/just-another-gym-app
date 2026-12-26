import GymCore
import SwiftUI

/// Latest body weight with its age. The whole row logs a new one.
struct BodyWeightRow: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let onLogWeight: () -> Void

    private var latest: BodyWeightEntry? {
        BodyWeightLog.latest(in: store.snapshot.bodyWeights)
    }

    private var weight: String? {
        latest.map { AppFormatting.formatWeight($0.weight, unit: store.weightUnit) }
    }

    private var age: String? {
        latest.map { AppFormatting.formatAge(of: $0.measuredAt, now: store.now()) }
    }

    var body: some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        Button(action: onLogWeight) {
            layout {
                HStack(spacing: 12) {
                    Image(systemName: "scalemass")
                        .font(.title3)
                        .foregroundStyle(.tint)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(weight ?? String(appLocalized: "Body weight"))
                            .font(.headline)
                            .foregroundStyle(Color.primary)
                        if let age {
                            Text(age)
                                .font(.caption)
                                .foregroundStyle(.secondaryText)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Label(String(appLocalized: "Log"), systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 32)
                    .background(Color(.tertiarySystemFill), in: Capsule())
                    .fixedSize()
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(String(appLocalized: "Log weight"))
        .accessibilityValue([weight, age].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAction { onLogWeight() }
    }
}
