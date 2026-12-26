import SwiftUI

/// Offers a lighter start after a long break. Without an answer the weight stays the same.
struct BreakSuggestion: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let weeks: Int
    let lighterWeight: String
    let currentWeight: String
    let onApply: () -> Void
    let onKeep: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .accessibilityHidden(true)
                Text(
                    "\(Text(String(appLocalized: "\(weeks) weeks off.")).bold()) \(Text(String(appLocalized: "Start lighter today?")))"
                )
            }
            .font(.footnote)
            .foregroundStyle(AppTheme.warningText(for: colorScheme))
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 8) { answers }
            } else {
                HStack(spacing: 8) { answers }
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(AppTheme.warningBackground(for: colorScheme))
        )
    }

    @ViewBuilder
    private var answers: some View {
        Button(action: onApply) {
            Text(String(appLocalized: "Apply \(lighterWeight)"))
                .font(.caption.weight(.bold))
                .frame(maxWidth: .infinity, minHeight: 44, maxHeight: .infinity)
        }
        .buttonStyle(.borderedProminent)

        Button(action: onKeep) {
            Text(String(appLocalized: "Keep \(currentWeight)"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.warningText(for: colorScheme))
                .frame(maxWidth: .infinity, minHeight: 44, maxHeight: .infinity)
        }
        .buttonStyle(.bordered)
    }
}
