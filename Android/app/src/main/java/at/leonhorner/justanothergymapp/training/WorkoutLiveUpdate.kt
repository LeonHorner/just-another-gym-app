package at.leonhorner.justanothergymapp.training

/**
 * How the workout notification is presented: as a Live Update (Android 16 and later)
 * or as a normal ongoing notification.
 */
internal data class WorkoutNotificationPresentation(
    val requestsPromotion: Boolean,
    /** Text of the status bar chip. `null` leaves the chip to the countdown or to the icon alone. */
    val chipText: String?,
    val isColorized: Boolean,
    /** Whether the separate alert about the end of the rest is still true. */
    val keepsFinishedAlert: Boolean,
) {
    companion object {
        fun of(
            phase: String,
            completedSets: Int,
            totalSets: Int,
            canPostLiveUpdates: Boolean,
            wasDismissed: Boolean,
        ): WorkoutNotificationPresentation {
            val isLiveUpdate = canPostLiveUpdates && !wasDismissed
            val isFinished = phase == WorkoutNotificationService.PHASE_REST_FINISHED ||
                phase == WorkoutNotificationService.PHASE_WORKOUT_COMPLETE
            return WorkoutNotificationPresentation(
                requestsPromotion = isLiveUpdate,
                chipText = when {
                    phase == WorkoutNotificationService.PHASE_RESTING -> null
                    phase == WorkoutNotificationService.PHASE_REST_FINISHED -> "0:00"
                    totalSets > 0 -> "$completedSets/$totalSets"
                    else -> null
                },
                // Android does not promote colorized notifications.
                isColorized = isFinished && !isLiveUpdate,
                keepsFinishedAlert = phase == WorkoutNotificationService.PHASE_REST_FINISHED,
            )
        }
    }
}
