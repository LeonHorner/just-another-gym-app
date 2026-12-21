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

/// Interactive Lock Screen and Dynamic Island rest timer powered by ActivityKit + AppIntents.
struct RestTimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestTimerAttributes.self) { context in
            lockScreenBanner(state: context.state)
                .activityBackgroundTint(context.state.isFinished ? Color.green.opacity(0.22) : Color(.secondarySystemBackground))
                .activitySystemActionForegroundColor(context.state.isFinished ? .green : .blue)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.exerciseName)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                        Text(context.state.setLabel)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    timerText(state: context.state)
                        .font(.title3.bold())
                        .monospacedDigit()
                }
                DynamicIslandExpandedRegion(.bottom) {
                    actionButtons(state: context.state)
                }
            } compactLeading: {
                Image(systemName: context.state.isFinished ? "checkmark.circle.fill" : "timer")
                    .foregroundStyle(context.state.isFinished ? .green : .blue)
            } compactTrailing: {
                if context.state.isFinished {
                    Text("0:00")
                        .font(.caption2.bold())
                        .foregroundStyle(.green)
                } else {
                    Text(timerInterval: Date()...max(Date(), context.state.endDate), countsDown: true)
                        .font(.caption2.bold())
                        .monospacedDigit()
                        .frame(maxWidth: 44)
                }
            } minimal: {
                Image(systemName: context.state.isFinished ? "checkmark.circle.fill" : "timer")
                    .foregroundStyle(context.state.isFinished ? .green : .blue)
            }
        }
    }

    private func lockScreenBanner(state: RestTimerAttributes.ContentState) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.exerciseName)
                        .font(.headline)
                        .lineLimit(1)
                    Text(
                        state.targetSummary.isEmpty
                            ? state.setLabel
                            : "\(state.setLabel) · \(state.targetSummary)"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Spacer()
                timerText(state: state)
                    .font(.title2.bold())
                    .monospacedDigit()
            }

            if !state.isFinished {
                let start = state.endDate.addingTimeInterval(-TimeInterval(max(1, state.totalSeconds)))
                ProgressView(timerInterval: start...max(start.addingTimeInterval(1), state.endDate), countsDown: true)
                    .tint(.blue)
            }

            actionButtons(state: state)
        }
        .padding(14)
    }

    @ViewBuilder
    private func timerText(state: RestTimerAttributes.ContentState) -> some View {
        if state.isFinished {
            Text(String(localized: "Rest finished"))
                .foregroundStyle(.green)
        } else {
            Text(timerInterval: Date()...max(Date(), state.endDate), countsDown: true)
                .foregroundStyle(.primary)
        }
    }

    private func actionButtons(state: RestTimerAttributes.ContentState) -> some View {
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

            Button(intent: SkipRestTimerIntent()) {
                Text(state.isFinished ? String(localized: "Done") : String(localized: "Skip"))
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(state.isFinished ? .green : .blue)
        }
    }
}
