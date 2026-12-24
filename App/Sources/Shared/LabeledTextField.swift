import SwiftUI

/// TextField with a permanently visible caption label above it so users can always see
/// what an entered value represents even after typing replaces the placeholder.
struct LabeledTextField: View {
    let title: String
    let placeholder: String
    @Binding var text: String
    var systemImage: String? = nil
    var axis: Axis = .horizontal
    var lineLimit: ClosedRange<Int>? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let systemImage {
                Label(title, systemImage: systemImage)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondaryText)
            } else {
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondaryText)
            }

            if let lineLimit {
                TextField(placeholder, text: $text, axis: axis)
                    .lineLimit(lineLimit)
            } else {
                TextField(placeholder, text: $text, axis: axis)
            }
        }
        .padding(.vertical, 2)
    }
}
