import GymCore
import SwiftUI

/// Interactive minimized workout pill floating above the tab bar (or inline when collapsed).
/// Covers the full width and height with `.contentShape(Rectangle())` so tapping anywhere opens the workout.
struct MinimizedWorkoutAccessoryView: View {
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    let vm: ActiveWorkoutViewModel
    let restTimer: RestTimerController
    let subtitle: String
    let onOpen: () -> Void

    private var isRestFinished: Bool {
        if case .finished = restTimer.state { return true }
        return false
    }

    var body: some View {
        Button(action: onOpen) {
            Group {
                if isRestFinished {
                    restFinishedContent
                } else if placement == .inline {
                    inlineContent
                } else {
                    expandedContent
                }
            }
            .padding(.horizontal, placement == .inline ? 10 : 12)
            // The pill is 48 points high, and iOS lets its text grow up to `.xxLarge`. More padding would shrink the lines.
            .padding(.vertical, 2)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(appLocalized: "Resume \(vm.title)"))
        .accessibilityValue(isRestFinished ? String(appLocalized: "Rest finished") : "")
        .accessibilityHint(String(appLocalized: "Opens the active workout"))
        .accessibilityAddTraits(.isButton)
    }

    /// Replaces title and badge so that "Rest finished" has the full width in every language.
    private var restFinishedContent: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(String(appLocalized: "Rest finished"))
                    .font((placement == .inline ? Font.caption : Font.subheadline).weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if placement != .inline {
                    Text(subtitle.isEmpty ? vm.title : subtitle)
                        .font(.caption2)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.primary)
        .attentionPulse()
    }

    private var inlineContent: some View {
        HStack(spacing: 6) {
            Image(systemName: "figure.strengthtraining.traditional")
                .font(.caption.weight(.bold))
                .foregroundStyle(.tint)
            Text(vm.title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            compactTrailingStatus
        }
    }

    private var expandedContent: some View {
        HStack(spacing: 10) {
            Image(systemName: "figure.strengthtraining.traditional")
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(Circle().fill(Color.accentColor))

            VStack(alignment: .leading, spacing: 1) {
                Text(vm.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }

            Spacer(minLength: 8)
            expandedTrailingBadge
        }
    }

    @ViewBuilder
    private var compactTrailingStatus: some View {
        switch restTimer.state {
        case .running:
            Text(AppFormatting.formatCountdown(seconds: restTimer.remainingSeconds))
                .font(.caption2.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(AppTheme.solidGreen))
        case .idle, .finished:
            Text("\(vm.completedWorkingSetCount)/\(vm.totalWorkingSetCount)")
                .font(.caption2.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(.secondaryText)
        }
    }

    @ViewBuilder
    private var expandedTrailingBadge: some View {
        switch restTimer.state {
        case .running:
            HStack(spacing: 4) {
                Image(systemName: "timer")
                Text(AppFormatting.formatCountdown(seconds: restTimer.remainingSeconds))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(AppTheme.solidGreen))
        case .idle, .finished:
            HStack(spacing: 4) {
                Image(systemName: "play.fill")
                    .font(.caption2)
                Text("\(vm.completedWorkingSetCount)/\(vm.totalWorkingSetCount)")
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.accentColor))
        }
    }
}
