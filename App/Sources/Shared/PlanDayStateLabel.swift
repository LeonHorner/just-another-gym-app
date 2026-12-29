import GymCore
import SwiftUI

/// Icon and text for the state of a day in the current cycle. Open days have no label.
struct PlanDayStateLabel: View {
    let state: PlanDayState

    var body: some View {
        switch state {
        case .trained:
            Label(String(appLocalized: "Done"), systemImage: "checkmark.circle.fill")
        case .skipped:
            Label(String(appLocalized: "Skipped"), systemImage: "forward.end.fill")
        case .next:
            Label(String(appLocalized: "Next"), systemImage: "arrow.right.circle")
        case .running:
            Label(String(appLocalized: "In progress"), systemImage: "play.circle.fill")
        case .open:
            EmptyView()
        }
    }
}
