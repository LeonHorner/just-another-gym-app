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
                .activitySystemActionForegroundColor(bannerAccent(for: context.state.phase))
        } dynamicIsland: { context in
            DynamicIsland {
                // The numbers come first, a long name of an exercise wraps or is shortened. The padding keeps
                // the content clear of the round corners.
                DynamicIslandExpandedRegion(.leading, priority: 1) {
                    Image(systemName: compactIcon(for: context.state.phase))
                        .foregroundStyle(islandAccent(for: context.state.phase))
                        .fixedSize()
                        .padding(.leading, 6)
                        .padding(.top, 4)
                        .accessibilityHidden(true)
                }
                DynamicIslandExpandedRegion(.trailing, priority: 1) {
                    islandValue(state: context.state)
                        .padding(.trailing, 6)
                        .padding(.top, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(statusTitle(for: context.state))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(islandAccent(for: context.state.phase))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        // The buttons with a suggestion are higher and leave room for one line; the system cuts off
                        // everything above 160 pt.
                        Text(context.state.exerciseTitle)
                            .font(.subheadline.weight(.bold))
                            .lineLimit(context.state.suggestionSummary == nil ? 2 : 1)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(nextSetDetailLine(state: context.state))
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    // Clear of the round corners at the bottom, which would cut off the buttons.
                    actionButtons(state: context.state)
                        .padding(.horizontal, 10)
                        .padding(.bottom, 6)
                }
            } compactLeading: {
                Image(systemName: compactIcon(for: context.state.phase))
                    .foregroundStyle(islandAccent(for: context.state.phase))
            } compactTrailing: {
                switch context.state.phase {
                case .resting:
                    Text(
                        timerInterval: Date()...max(Date(), context.state.endDate),
                        countsDown: true
                    )
                    .font(.caption2.bold())
                    .monospacedDigit()
                    .frame(maxWidth: 44)
                case .restFinished:
                    Text("0:00")
                        .font(.caption2.bold())
                        .foregroundStyle(islandAccent(for: .restFinished))
                        .monospacedDigit()
                case .ready, .workoutComplete:
                    Text("\(context.state.completedSets)/\(context.state.totalSets)")
                        .font(.caption2.bold())
                        .monospacedDigit()
                        .foregroundStyle(
                            context.state.phase == .workoutComplete
                                ? islandAccent(for: .workoutComplete) : .primary
                        )
                }
            } minimal: {
                Image(systemName: compactIcon(for: context.state.phase))
                    .foregroundStyle(islandAccent(for: context.state.phase))
            }
        }
    }

    private func lockScreenBanner(state: RestTimerAttributes.ContentState) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            // Top status row: state badge left, timer/progress right
            HStack(alignment: .center, spacing: 8) {
                statusBadge(state: state)
                Spacer(minLength: 8)
                statusValue(state: state, countdownFont: .title.bold())
                    // The digits need less than the line height; the Lock Screen cuts off everything above 160 pt.
                    .padding(.vertical, state.phase == .resting ? -8 : 0)
            }

            if state.suggestionSummary == nil {
                // Full-width exercise title and next-set prescription
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.exerciseTitle)
                        .font(.headline)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(nextSetDetailLine(state: state))
                        .font(.subheadline.weight(.medium))
                        .monospacedDigit()
                        .opacity(0.85)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                // The buttons show the values, so the title and the set share one line.
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(state.exerciseTitle)
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    Text(state.setLabel)
                        .font(.subheadline.weight(.medium))
                        .monospacedDigit()
                        .fixedSize()
                }
            }

            if state.phase == .resting {
                let start = state.endDate.addingTimeInterval(
                    -TimeInterval(max(1, state.totalSeconds))
                )
                ProgressView(
                    timerInterval: start...max(start.addingTimeInterval(1), state.endDate),
                    countsDown: true,
                    label: { EmptyView() },
                    currentValueLabel: { EmptyView() }
                )
                .tint(.white)
                .accessibilityHidden(true)
            }

            actionButtons(state: state)
        }
        .padding(14)
        .foregroundStyle(solidBackground(for: state.phase) == nil ? Color.primary : Color.white)
        .background { OpaqueBannerBackground(color: solidBackground(for: state.phase)) }
    }

    /// Icon and name of the state: inverted on the green of a running rest, filled when the rest is over, and outlined
    /// when ready for the next set, so that the states differ in more than color.
    private func statusBadge(state: RestTimerAttributes.ContentState) -> some View {
        let background = solidBackground(for: state.phase)
        return Label(statusTitle(for: state), systemImage: compactIcon(for: state.phase))
            .font(.footnote.weight(.bold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(
                background ?? (state.phase == .restFinished ? Color.white : Color.primary)
            )
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background {
                switch state.phase {
                case .ready: Capsule().strokeBorder(Color.blue, lineWidth: 1.5)
                case .restFinished: Capsule().fill(Self.solidBlue)
                case .resting, .workoutComplete: Capsule().fill(Color.white)
                }
            }
    }

    /// The one number that matters in the current phase: remaining rest or logged sets of the workout.
    @ViewBuilder
    private func statusValue(
        state: RestTimerAttributes.ContentState,
        countdownFont: Font = .title3.bold()
    ) -> some View {
        switch state.phase {
        case .resting:
            Text(timerInterval: Date()...max(Date(), state.endDate), countsDown: true)
                .font(countdownFont)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 100, alignment: .trailing)
        case .restFinished, .ready, .workoutComplete:
            Text(text("\(state.completedSets)/\(state.totalSets) sets", state))
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    /// The number of `statusValue` in one line and as narrow as possible.
    @ViewBuilder
    private func islandValue(state: RestTimerAttributes.ContentState) -> some View {
        if state.phase == .resting {
            // A countdown takes all the width it gets, so a hidden text reserves the space.
            Text(verbatim: "10:00")
                .hidden()
                .overlay(alignment: .trailing) {
                    Text(timerInterval: Date()...max(Date(), state.endDate), countsDown: true)
                        .multilineTextAlignment(.trailing)
                }
                .font(.title3.bold())
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
        } else {
            Text(verbatim: "\(state.completedSets)/\(state.totalSets)")
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
                .accessibilityLabel(text("\(state.completedSets)/\(state.totalSets) sets", state))
        }
    }

    @ViewBuilder
    private func actionButtons(state: RestTimerAttributes.ContentState) -> some View {
        if let suggestion = state.suggestionSummary {
            suggestionButtons(suggestion: suggestion, state: state)
        } else {
            defaultButtons(state: state)
        }
    }

    /// Two ways to log the set, each with the values it logs. Logging also ends the rest, so one rest button is enough.
    private func suggestionButtons(suggestion: String, state: RestTimerAttributes.ContentState)
        -> some View
    {
        let background = solidBackground(for: state.phase)
        return HStack(spacing: 8) {
            if state.phase != .ready {
                Button(intent: ExtendRestTimerIntent(seconds: 15)) {
                    Text("+15 s")
                        .font(.caption.weight(.semibold))
                        .fixedSize()
                        .frame(maxHeight: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(background == nil ? nil : Color.white)
            }

            Button(intent: UseSuggestionIntent()) {
                valueLabel(Text(text("Suggestion", state)), values: suggestion)
            }
            .buttonStyle(.bordered)
            .tint(background == nil ? Color.blue : Color.white)
            .accessibilityLabel(Text("\(text("Use suggestion", state)), \(suggestion)"))

            if state.canCheckOff {
                Button(intent: CheckOffCurrentSetIntent()) {
                    valueLabel(
                        Text("\(Image(systemName: "checkmark")) \(text("Check off", state))"),
                        values: state.targetSummary
                    )
                    .foregroundStyle(background ?? Color.white)
                }
                .buttonStyle(.borderedProminent)
                .tint(background == nil ? Self.solidBlue : Color.white)
                .accessibilityLabel(Text("\(text("Check off", state)), \(state.targetSummary)"))
            }
        }
        .buttonBorderShape(.roundedRectangle(radius: 14))
        .fixedSize(horizontal: false, vertical: true)
    }

    private func valueLabel(_ title: Text, values: String) -> some View {
        VStack(spacing: 0) {
            title
                .font(.caption2.weight(.semibold))
            Text(values)
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func defaultButtons(state: RestTimerAttributes.ContentState) -> some View {
        switch state.phase {
        case .resting:
            HStack(spacing: 8) {
                Button(intent: ExtendRestTimerIntent(seconds: 15)) {
                    Text("+15 s")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.white)

                Button(intent: SkipRestTimerIntent()) {
                    Text(text("Skip", state))
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.white)

                if state.canCheckOff {
                    Button(intent: CheckOffCurrentSetIntent()) {
                        Label(text("Check off", state), systemImage: "checkmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Self.solidGreen)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.white)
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
                        Label(text("Check off", state), systemImage: "checkmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Self.solidBlue)
                }
            }
        case .ready:
            if state.canCheckOff {
                Button(intent: CheckOffCurrentSetIntent()) {
                    Label(text("Check off set", state), systemImage: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Self.solidBlue)
            } else {
                Text(text("Open app to enter weight", state))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .workoutComplete:
            Text(text("Open app to finish workout", state))
                .font(.caption.weight(.medium))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func nextSetDetailLine(state: RestTimerAttributes.ContentState) -> String {
        if state.suggestionSummary != nil {
            return state.setLabel
        }
        if state.setLabel.isEmpty {
            return state.targetSummary
        }
        if state.targetSummary.isEmpty {
            return state.setLabel
        }
        return "\(state.setLabel) · \(state.targetSummary)"
    }

    private func text(_ key: String.LocalizationValue, _ state: RestTimerAttributes.ContentState)
        -> String
    {
        LocalizedText.string(
            key,
            languageCode: state.languageCode ?? Bundle.main.preferredLocalizations.first ?? "en"
        )
    }

    private func statusTitle(for state: RestTimerAttributes.ContentState) -> String {
        switch state.phase {
        case .ready: return text("Up next", state)
        case .resting: return text("Rest", state)
        case .restFinished: return text("Rest finished", state)
        case .workoutComplete: return text("Workout complete", state)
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

    /// Solid green that keeps white text at 6:1 or better in Light and Dark Mode.
    private static let solidGreen = Color(red: 0.07, green: 0.42, blue: 0.18)
    /// Dark blue that keeps white text at 6:1 in Light and Dark Mode.
    private static let solidBlue = Color(red: 0, green: 0.34, blue: 0.85)
    /// Light green and blue for text on the always black Dynamic Island.
    private static let islandGreen = Color(red: 0.54, green: 0.91, blue: 0.63)
    private static let islandBlue = Color(red: 0.3, green: 0.64, blue: 1)

    /// Green while resting and at the end of the workout. `nil` keeps the normal background.
    private func solidBackground(for phase: LiveActivityPhase) -> Color? {
        switch phase {
        case .ready, .restFinished: return nil
        case .resting, .workoutComplete: return Self.solidGreen
        }
    }

    private func bannerAccent(for phase: LiveActivityPhase) -> Color {
        solidBackground(for: phase) == nil ? .blue : .white
    }

    private func islandAccent(for phase: LiveActivityPhase) -> Color {
        switch phase {
        case .ready, .restFinished: return Self.islandBlue
        case .resting, .workoutComplete: return Self.islandGreen
        }
    }

    private func backgroundTint(for phase: LiveActivityPhase) -> Color {
        solidBackground(for: phase) ?? Color(.secondarySystemBackground)
    }
}

/// Covers the whole banner, because the system can let the wallpaper show through the tint of a Live Activity.
private struct OpaqueBannerBackground: View {
    /// `nil` uses the normal background of the current appearance.
    let color: Color?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        color ?? (colorScheme == .dark ? Self.dark : Self.light)
    }

    /// Fixed values of `secondarySystemBackground`.
    private static let dark = Color(red: 0.11, green: 0.11, blue: 0.118)
    private static let light = Color(red: 0.949, green: 0.949, blue: 0.969)
}
