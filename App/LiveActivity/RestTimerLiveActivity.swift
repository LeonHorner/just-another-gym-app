import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct RestTimerLiveActivityBundle: WidgetBundle {
    var body: some Widget {
        RestTimerLiveActivity()
    }
}

/// Persistent interactive Lock Screen and Dynamic Island workout Live Activity.
/// Keeps the timer/status badge top-right so the exercise title spans the full width,
/// stays visible between sets and after rest finishes, and lets the user check off
/// the current set directly from the Lock Screen or Dynamic Island.
struct RestTimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestTimerAttributes.self) { context in
            lockScreenBanner(state: context.state)
                .activityBackgroundTint(backgroundTint(for: context.state.phase))
                .activitySystemActionForegroundColor(accentColor(for: context.state.phase))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(statusTitle(for: context.state.phase))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(accentColor(for: context.state.phase))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    timerHeaderBadge(state: context.state)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.exerciseName)
                            .font(.subheadline.weight(.bold))
                            .lineLimit(2)
                        Text(nextSetDetailLine(state: context.state))
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    actionButtons(state: context.state)
                }
            } compactLeading: {
                Image(systemName: compactIcon(for: context.state.phase))
                    .foregroundStyle(accentColor(for: context.state.phase))
            } compactTrailing: {
                switch context.state.phase {
                case .resting:
                    Text(timerInterval: Date()...max(Date(), context.state.endDate), countsDown: true)
                        .font(.caption2.bold())
                        .monospacedDigit()
                        .frame(maxWidth: 44)
                case .restFinished:
                    Text("0:00")
                        .font(.caption2.bold())
                        .foregroundStyle(.green)
                        .monospacedDigit()
                case .ready, .workoutComplete:
                    Text("\(context.state.completedSets)/\(context.state.totalSets)")
                        .font(.caption2.bold())
                        .monospacedDigit()
                        .foregroundStyle(context.state.phase == .workoutComplete ? .green : .primary)
                }
            } minimal: {
                Image(systemName: compactIcon(for: context.state.phase))
                    .foregroundStyle(accentColor(for: context.state.phase))
            }
        }
    }

    private func lockScreenBanner(state: RestTimerAttributes.ContentState) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            // Top compact status row: status label left, timer/progress badge right
            HStack(alignment: .center, spacing: 8) {
                Label(statusTitle(for: state.phase), systemImage: compactIcon(for: state.phase))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accentColor(for: state.phase))
                Spacer(minLength: 8)
                timerHeaderBadge(state: state)
            }

            // Full-width exercise title and next-set prescription
            VStack(alignment: .leading, spacing: 2) {
                Text(state.exerciseName)
                    .font(.headline)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(nextSetDetailLine(state: state))
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if state.phase == .resting {
                let start = state.endDate.addingTimeInterval(-TimeInterval(max(1, state.totalSeconds)))
                ProgressView(timerInterval: start...max(start.addingTimeInterval(1), state.endDate), countsDown: true)
                    .tint(.blue)
            }

            actionButtons(state: state)
        }
        .padding(14)
    }

    @ViewBuilder
    private func timerHeaderBadge(state: RestTimerAttributes.ContentState) -> some View {
        switch state.phase {
        case .resting:
            HStack(spacing: 4) {
                Image(systemName: "timer")
                    .font(.caption.weight(.semibold))
                Text(timerInterval: Date()...max(Date(), state.endDate), countsDown: true)
                    .font(.subheadline.bold())
                    .monospacedDigit()
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(Color.blue.opacity(0.16)))
        case .restFinished:
            Text("0:00")
                .font(.subheadline.bold())
                .monospacedDigit()
                .foregroundStyle(.green)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color.green.opacity(0.18)))
        case .ready, .workoutComplete:
            Text("\(state.completedSets)/\(state.totalSets)")
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(state.phase == .workoutComplete ? .green : .secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color(.tertiarySystemFill)))
        }
    }

    @ViewBuilder
    private func actionButtons(state: RestTimerAttributes.ContentState) -> some View {
        switch state.phase {
        case .resting:
            HStack(spacing: 8) {
                Button(intent: ExtendRestTimerIntent(seconds: 15)) {
                    Text("+15 s")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Button(intent: SkipRestTimerIntent()) {
                    Text(String(localized: "Skip"))
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                if state.canCheckOff {
                    Button(intent: CheckOffCurrentSetIntent()) {
                        Label(String(localized: "Check off"), systemImage: "checkmark")
                            .font(.caption.weight(.bold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
                }
            }
        case .restFinished:
            HStack(spacing: 8) {
                Button(intent: ExtendRestTimerIntent(seconds: 15)) {
                    Text("+15 s")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Button(intent: ExtendRestTimerIntent(seconds: 30)) {
                    Text("+30 s")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                if state.canCheckOff {
                    Button(intent: CheckOffCurrentSetIntent()) {
                        Label(String(localized: "Check off"), systemImage: "checkmark")
                            .font(.caption.weight(.bold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                }
            }
        case .ready:
            if state.canCheckOff {
                Button(intent: CheckOffCurrentSetIntent()) {
                    Label(String(localized: "Check off set"), systemImage: "checkmark")
                        .font(.caption.weight(.bold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)
            } else {
                Text(String(localized: "Open app to enter weight"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .workoutComplete:
            Text(String(localized: "Open app to finish workout"))
                .font(.caption.weight(.medium))
                .foregroundStyle(.green)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func nextSetDetailLine(state: RestTimerAttributes.ContentState) -> String {
        if state.setLabel.isEmpty {
            return state.targetSummary
        }
        if state.targetSummary.isEmpty {
            return state.setLabel
        }
        return "\(state.setLabel) · \(state.targetSummary)"
    }

    private func statusTitle(for phase: LiveActivityPhase) -> String {
        switch phase {
        case .ready: return String(localized: "Up next")
        case .resting: return String(localized: "Rest")
        case .restFinished: return String(localized: "Rest finished")
        case .workoutComplete: return String(localized: "Workout complete")
        }
    }

    private func compactIcon(for phase: LiveActivityPhase) -> String {
        switch phase {
        case .ready: return "dumbbell.fill"
        case .resting: return "timer"
        case .restFinished: return "checkmark.circle.fill"
        case .workoutComplete: return "flag.checkered"
        }
    }

    private func accentColor(for phase: LiveActivityPhase) -> Color {
        switch phase {
        case .ready, .resting: return .blue
        case .restFinished, .workoutComplete: return .green
        }
    }

    private func backgroundTint(for phase: LiveActivityPhase) -> Color {
        switch phase {
        case .restFinished, .workoutComplete:
            return Color.green.opacity(0.20)
        case .ready, .resting:
            return Color(.secondarySystemBackground)
        }
    }
}
