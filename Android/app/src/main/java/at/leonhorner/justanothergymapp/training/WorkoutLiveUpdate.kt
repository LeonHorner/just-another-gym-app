package at.leonhorner.justanothergymapp.training

/** Action buttons of the workout notification. */
internal enum class WorkoutNotificationAction {
    Extend15,
    Extend30,
    SkipRest,
    DismissFinished,
    UseSuggestion,
    CheckOff,
}

/** The buttons for a phase in display order. Android shows at most three. */
internal fun workoutNotificationActions(
    phase: String,
    canCheckOff: Boolean,
    hasSuggestion: Boolean,
): List<WorkoutNotificationAction> = buildList {
    if (phase == WorkoutNotificationService.PHASE_WORKOUT_COMPLETE) return@buildList
    val isResting = phase == WorkoutNotificationService.PHASE_RESTING
    if (isResting || phase == WorkoutNotificationService.PHASE_REST_FINISHED) {
        add(WorkoutNotificationAction.Extend15)
        // Logging the set also ends the rest, so the suggestion takes the place of the second rest
        // button.
        if (!hasSuggestion) {
            if (!isResting || !canCheckOff) add(WorkoutNotificationAction.Extend30)
            if (isResting) add(WorkoutNotificationAction.SkipRest)
            if (!isResting && !canCheckOff) add(WorkoutNotificationAction.DismissFinished)
        }
    }
    if (hasSuggestion) add(WorkoutNotificationAction.UseSuggestion)
    if (canCheckOff) add(WorkoutNotificationAction.CheckOff)
}

/**
 * How the workout notification is presented: as a Live Update (Android 16 and later) or as a normal
 * ongoing notification.
 */
internal data class WorkoutNotificationPresentation(
    val requestsPromotion: Boolean,
    /**
     * Text of the status bar chip. `null` leaves the chip to the countdown or to the icon alone.
     */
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
            val isGreen =
                phase == WorkoutNotificationService.PHASE_RESTING ||
                    phase == WorkoutNotificationService.PHASE_WORKOUT_COMPLETE
            return WorkoutNotificationPresentation(
                requestsPromotion = isLiveUpdate,
                chipText =
                    when {
                        phase == WorkoutNotificationService.PHASE_RESTING -> null
                        phase == WorkoutNotificationService.PHASE_REST_FINISHED -> "0:00"
                        totalSets > 0 -> "$completedSets/$totalSets"
                        else -> null
                    },
                // Android does not promote colorized notifications.
                isColorized = isGreen && !isLiveUpdate,
                keepsFinishedAlert = phase == WorkoutNotificationService.PHASE_REST_FINISHED,
            )
        }
    }
}
