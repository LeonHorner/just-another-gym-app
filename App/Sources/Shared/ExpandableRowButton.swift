import SwiftUI

/// Title and summary of something that opens below. The whole row reacts to a tap.
struct ExpandableRowButton<Accessory: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let title: String
    let summary: String
    let isExpanded: Bool
    var titleFont: Font = .headline
    let toggle: () -> Void
    /// Icon or label in front of the arrow, below the title with large text.
    @ViewBuilder let accessory: Accessory

    var body: some View {
        Button {
            withAnimation { toggle() }
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(titleFont)
                        .foregroundStyle(.primary)
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                    if dynamicTypeSize.isAccessibilitySize { accessory }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if !dynamicTypeSize.isAccessibilitySize { accessory }
                Image(systemName: "chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondaryText)
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        // Without this the whole row of the list would act as the button.
        .buttonStyle(.borderless)
        .accessibilityElement(children: .combine)
        .accessibilityValue(
            isExpanded ? String(appLocalized: "Expanded") : String(appLocalized: "Collapsed")
        )
    }
}

extension ExpandableRowButton where Accessory == EmptyView {
    init(
        title: String,
        summary: String,
        isExpanded: Bool,
        titleFont: Font = .headline,
        toggle: @escaping () -> Void
    ) {
        self.init(
            title: title,
            summary: summary,
            isExpanded: isExpanded,
            titleFont: titleFont,
            toggle: toggle
        ) { EmptyView() }
    }
}
