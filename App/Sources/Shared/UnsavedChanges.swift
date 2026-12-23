import SwiftUI

extension View {
    /// Adds the cancel button of an editor and asks before entered changes are discarded.
    /// - Parameter showsBackButton: For pushed screens. The back button stays until something was changed.
    func confirmsDiscardingChanges(
        _ hasChanges: Bool,
        showsBackButton: Bool = false,
        onDiscard: @escaping () -> Void
    ) -> some View {
        modifier(UnsavedChangesModifier(hasChanges: hasChanges, showsBackButton: showsBackButton, onDiscard: onDiscard))
    }
}

private struct UnsavedChangesModifier: ViewModifier {
    let hasChanges: Bool
    let showsBackButton: Bool
    let onDiscard: () -> Void

    @State private var asksToDiscard = false

    func body(content: Content) -> some View {
        content
            .toolbar {
                if hasChanges || !showsBackButton {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(String(localized: "Cancel")) {
                            if hasChanges {
                                asksToDiscard = true
                            } else {
                                onDiscard()
                            }
                        }
                    }
                }
            }
            .navigationBarBackButtonHidden(hasChanges && showsBackButton)
            .interactiveDismissDisabled(hasChanges)
            .alert(String(localized: "Discard changes?"), isPresented: $asksToDiscard) {
                Button(String(localized: "Discard"), role: .destructive, action: onDiscard)
                Button(String(localized: "Keep editing"), role: .cancel) {}
            } message: {
                Text(String(localized: "Your changes have not been saved yet."))
            }
    }
}
