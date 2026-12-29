import SwiftUI

/// Box in the button that checks off a set: green for a logged set, blue for the next one, empty for the others.
struct SetCheckOffBadge: View {
    let isCompleted: Bool
    /// Whether this is the next open set.
    let isNext: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        if isCompleted || isNext {
            Image(systemName: "checkmark")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(shape.fill(isCompleted ? Color.green : Color.accentColor))
        } else {
            shape.strokeBorder(Color(.tertiaryLabel), lineWidth: 1.5)
                .frame(width: 34, height: 34)
        }
    }
}
