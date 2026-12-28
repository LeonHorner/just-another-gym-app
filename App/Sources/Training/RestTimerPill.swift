import GymCore
import SwiftUI

/// Rest timer above the main button of the workout: starts, shows and adjusts the rest.
struct RestTimerPill: View {
    @Environment(GymStore.self) private var store
    let viewModel: ActiveWorkoutViewModel
    let restTimer: RestTimerController

    var body: some View {
        switch restTimer.state {
        case .idle:
            // Offered after the first logged set so a skipped rest can be started again.
            if viewModel.completedSetCount > 0, let event = viewModel.manualRestEvent(store: store),
                event.restSeconds > 0
            {
                Button {
                    restTimer.handleSetRestEvent(
                        sessionId: viewModel.sessionId,
                        event: event,
                        hasRequestedPermission: store.hasRequestedNotificationPermission,
                        onMarkPermissionRequested: { store.markNotificationPermissionRequested() }
                    )
                } label: {
                    Label(
                        String(
                            appLocalized:
                                "Start rest · \(AppFormatting.formatCountdown(seconds: event.restSeconds))"
                        ),
                        systemImage: "timer"
                    )
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.tint)
                .padding(.horizontal)
                .padding(.bottom, 4)
            }
        case .running:
            restTimerBar(
                primaryAdjustment: ("−15 s", -15, String(appLocalized: "Subtract 15 seconds")),
                secondaryAdjustment: ("+15 s", 15, String(appLocalized: "Add 15 seconds"))
            ) {
                Label(
                    AppFormatting.formatCountdown(seconds: restTimer.remainingSeconds),
                    systemImage: "timer"
                )
                .font(.headline.monospacedDigit())
            }
            .foregroundStyle(.white)
            .tint(.white)
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(AppTheme.solidGreen)
            )
            .padding(.horizontal)
            .padding(.bottom, 8)
        case .finished:
            restTimerBar(
                primaryAdjustment: ("+15 s", 15, String(appLocalized: "Add 15 seconds")),
                secondaryAdjustment: ("+30 s", 30, String(appLocalized: "Add 30 seconds"))
            ) {
                Label(String(appLocalized: "Rest finished"), systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.bold))
            }
            .liquidGlassChrome(in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .attentionPulse()
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
    }

    private typealias RestAdjustment = (title: String, delta: Int, label: String)

    /// One row when the status text fits completely, otherwise the adjust buttons move to a second row.
    private func restTimerBar<Status: View>(
        primaryAdjustment: RestAdjustment,
        secondaryAdjustment: RestAdjustment,
        @ViewBuilder status: () -> Status
    ) -> some View {
        let status = status()
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                status
                    .fixedSize()
                Spacer(minLength: 6)
                restAdjustButton(primaryAdjustment, expand: false)
                restAdjustButton(secondaryAdjustment, expand: false)
                restDismissButton
            }
            .padding(.vertical, 4)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    status
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 6)
                    restDismissButton
                }
                HStack(spacing: 8) {
                    restAdjustButton(primaryAdjustment, expand: true)
                    restAdjustButton(secondaryAdjustment, expand: true)
                }
            }
            .padding(.vertical, 10)
        }
        .padding(.horizontal, 14)
    }

    private func restAdjustButton(_ adjustment: RestAdjustment, expand: Bool) -> some View {
        Button {
            restTimer.adjust(by: adjustment.delta, sessionId: viewModel.sessionId)
        } label: {
            Text(adjustment.title)
                .font(.caption.weight(.bold))
                .frame(minWidth: 44, maxWidth: expand ? .infinity : nil, minHeight: 44)
        }
        .buttonStyle(.bordered)
        .accessibilityLabel(adjustment.label)
    }

    private var restDismissButton: some View {
        Button {
            restTimer.cancelAndDismiss()
        } label: {
            Image(systemName: "xmark")
                .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel(String(appLocalized: "Dismiss rest timer"))
    }
}
