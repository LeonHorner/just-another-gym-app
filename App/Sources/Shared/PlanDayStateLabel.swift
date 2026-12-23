import GymCore
import SwiftUI

/// Icon and text for the state of a day in the current cycle. Open days have no label.
struct PlanDayStateLabel: View {
    let state: PlanDayState

    var body: some View {
        switch state {
        case .trained:
            Label(String(localized: "Done"), systemImage: "checkmark.circle.fill")
        case .skipped:
            Label(String(localized: "Skipped"), systemImage: "forward.end.fill")
        case .next:
            Label(String(localized: "Next"), systemImage: "arrow.right.circle")
        case .open:
            EmptyView()
        }
    }
}
