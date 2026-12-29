import SwiftUI

/// Box in the button that checks off a set: green for a logged set, blue for the next one, empty for the others.
/// The checkmark takes its size from the box, so that it stays inside at every text size.
struct SetCheckOffBadge: View {
    let isCompleted: Bool
    /// Whether this is the next open set.
    let isNext: Bool
    /// Size up to which the box grows with the text.
    let maxSize: CGFloat

    private static let defaultSize: CGFloat = 34

    @ScaledMetric(relativeTo: .subheadline) private var scaledSize = Self.defaultSize

    var body: some View {
        let size = min(max(scaledSize, Self.defaultSize), maxSize)
        let relativeSize = size / Self.defaultSize
        let shape = RoundedRectangle(cornerRadius: 11 * relativeSize, style: .continuous)
        if isCompleted || isNext {
            Image(systemName: "checkmark")
                // 15 points is the subheadline at the default text size.
                .font(.system(size: 15 * relativeSize, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(shape.fill(isCompleted ? Color.green : Color.accentColor))
        } else {
            shape.strokeBorder(Color(.tertiaryLabel), lineWidth: 1.5)
                .frame(width: size, height: size)
        }
    }
}
