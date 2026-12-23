import SwiftUI

/// Floating message with an undo and a dismiss action, shown after something was removed.
struct UndoBanner: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let message: String
    let onUndo: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        messageText
                        Spacer()
                        dismissButton
                    }
                    Button(action: onUndo) {
                        Text(String(appLocalized: "Undo"))
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .liquidGlassChrome(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            } else {
                HStack {
                    messageText
                    Spacer()
                    Button(String(appLocalized: "Undo"), action: onUndo)
                        .fontWeight(.semibold)
                        .frame(minHeight: 44)
                    dismissButton
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
                .liquidGlassChrome(in: Capsule())
            }
        }
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    private var messageText: some View {
        Text(message)
            .font(.subheadline.weight(.medium))
    }

    private var dismissButton: some View {
        Button(action: onDismiss) {
            Image(systemName: "xmark")
                .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel(String(appLocalized: "Dismiss"))
    }
}
