import GymCore
import SwiftUI

/// Checklist of the machines a gym has. Every tap is saved at once, so several can be chosen in a row.
struct GymVariantsSheet: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let gymId: UUID

    @State private var searchText = ""
    /// Fixed when the sheet opens, so that a row does not jump to the other section when it is tapped.
    @State private var knownIds: Set<UUID>?

    var body: some View {
        let variants = store.snapshot.variants.filter { $0.gymAvailability == .selectedGyms }
        let knownIds = self.knownIds ?? Self.knownIds(in: variants)
        let known = options(variants.filter { knownIds.contains($0.id) })
        let others = options(variants.filter { !knownIds.contains($0.id) })
        NavigationStack {
            List {
                if !known.isEmpty {
                    Section(String(appLocalized: "Your machines")) {
                        rows(known)
                    }
                }
                if !unknown.isEmpty {
                    Section(String(appLocalized: "More from the library")) {
                        rows(others)
                    }
                }
            }
            .overlay {
                if known.isEmpty && unknown.isEmpty {
                    if searchText.isEmpty {
                        ContentUnavailableView(
                            String(appLocalized: "No exercise variants yet"),
                            systemImage: "dumbbell"
                        )
                    } else {
                        ContentUnavailableView.search(text: searchText)
                    }
                }
            }
            .onAppear {
                if self.knownIds == nil { self.knownIds = knownIds }
            }
            .scrollDismissesKeyboard(.interactively)
            .searchable(
                text: $searchText,
                prompt: String(appLocalized: "Search exercises or equipment")
            )
            .navigationTitle(String(appLocalized: "Choose machines"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(appLocalized: "Done")) { dismiss() }
                }
            }
        }
    }

    /// Variants with a gym or a name are machines the user knows. The others come with the library.
    static func knownIds(in variants: [Variant]) -> Set<UUID> {
        Set(variants.filter { !$0.gymIds.isEmpty || $0.name != nil }.map(\.id))
    }

    private func options(_ variants: [Variant]) -> [VariantOption] {
        VariantOption.search(
            VariantOption.sorted(variants, exercises: store.snapshot.exercises),
            query: searchText
        )
    }

    private func rows(_ options: [VariantOption]) -> some View {
        ForEach(options) { option in
            if let variant = store.snapshot.variants.first(where: { $0.id == option.id }) {
                row(option, variant: variant)
            }
        }
    }

    private func row(_ option: VariantOption, variant: Variant) -> some View {
        let isHere = variant.gymIds.contains(gymId)
        let otherGyms = store.snapshot.gyms
            .filter { $0.id != gymId && variant.gymIds.contains($0.id) }
            .map(\.name)
        return Button {
            if isHere {
                store.removeVariant(variant.id, fromGym: gymId)
            } else {
                store.adoptVariant(variant.id, forGym: gymId)
            }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(option.exerciseName)
                        .foregroundStyle(Color.primary)
                    Text(option.equipment)
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                    if !otherGyms.isEmpty {
                        Text(
                            String(
                                appLocalized: "Also at \(otherGyms.joined(separator: ", "))"
                            )
                        )
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                    }
                }
                Spacer()
                Image(systemName: isHere ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isHere ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondaryText))
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
        }
        .accessibilityAddTraits(isHere ? .isSelected : [])
    }
}
