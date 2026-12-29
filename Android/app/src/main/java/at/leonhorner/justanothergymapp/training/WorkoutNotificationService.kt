package at.leonhorner.justanothergymapp.training

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.Uri
import android.os.Build
import android.os.IBinder
import androidx.compose.ui.graphics.toArgb
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import at.leonhorner.justanothergymapp.MainActivity
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.data.CustomRestSound
import at.leonhorner.justanothergymapp.data.RestNotificationSettings
import at.leonhorner.justanothergymapp.data.RestNotificationSound
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens

/**
 * In-process callback bridge connecting notification action buttons to the active workout manager.
 */
object WorkoutNotificationBridge {
    var onExtendRest: ((Int) -> Unit)? = null
    var onSkipRest: (() -> Unit)? = null
    var onDismissRestFinished: (() -> Unit)? = null
    var onCheckOffCurrentSet: (() -> Unit)? = null
    var onUseSuggestion: (() -> Unit)? = null

    fun clear() {
        onExtendRest = null
        onSkipRest = null
        onDismissRestFinished = null
        onCheckOffCurrentSet = null
        onUseSuggestion = null
    }
}

/**
 * Persistent ongoing Foreground Service notification serving as the Android counterpart to the iOS
 * Live Activity: shows active exercise, set progress, live countdown chronometer, and direct action
 * buttons (extend, skip or dismiss the rest, check off the next set with its entered or its
 * suggested values). On Android 16 and later it is a Live Update with a chip in the status bar.
 */
class WorkoutNotificationService : Service() {
    /**
     * Whether the user dismissed the Live Update of this workout. It must not come back on its own.
     */
    private var liveUpdateDismissed = false

    /** Texts in the app language, which a service does not get on its own before Android 13. */
    private lateinit var localized: Context

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_EXTEND_15 -> {
                WorkoutNotificationBridge.onExtendRest?.invoke(15)
                return START_NOT_STICKY
            }
            ACTION_EXTEND_30 -> {
                WorkoutNotificationBridge.onExtendRest?.invoke(30)
                return START_NOT_STICKY
            }
            ACTION_SKIP_REST -> {
                WorkoutNotificationBridge.onSkipRest?.invoke()
                return START_NOT_STICKY
            }
            ACTION_DISMISS_FINISHED -> {
                WorkoutNotificationBridge.onDismissRestFinished?.invoke()
                return START_NOT_STICKY
            }
            ACTION_CHECK_OFF -> {
                WorkoutNotificationBridge.onCheckOffCurrentSet?.invoke()
                return START_NOT_STICKY
            }
            ACTION_USE_SUGGESTION -> {
                WorkoutNotificationBridge.onUseSuggestion?.invoke()
                return START_NOT_STICKY
            }
            ACTION_LIVE_UPDATE_DISMISSED -> {
                liveUpdateDismissed = true
                return START_NOT_STICKY
            }
            ACTION_STOP -> {
                liveUpdateDismissed = false
                cancelFinishedAlert()
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_UPDATE -> {
                localized = ContextCompat.getContextForLanguage(this)
                ensureChannels()
                val presentation = presentationFor(intent)
                val notification = buildNotification(intent, presentation)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                    startForeground(
                        NOTIFICATION_ID,
                        notification,
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
                    )
                } else {
                    startForeground(NOTIFICATION_ID, notification)
                }
                if (!presentation.keepsFinishedAlert) cancelFinishedAlert()
                finishedAlertOf(intent)?.let { settings ->
                    postFinishedAlert(
                        settings = settings,
                        title = intent.getStringExtra(EXTRA_EXERCISE_NAME).orEmpty(),
                        target = intent.getStringExtra(EXTRA_TARGET_SUMMARY).orEmpty(),
                    )
                }
            }
        }
        return START_STICKY
    }

    private fun presentationFor(intent: Intent) =
        WorkoutNotificationPresentation.of(
            phase = intent.getStringExtra(EXTRA_PHASE) ?: PHASE_READY,
            completedSets = intent.getIntExtra(EXTRA_COMPLETED_SETS, 0),
            totalSets = intent.getIntExtra(EXTRA_TOTAL_SETS, 0),
            canPostLiveUpdates =
                NotificationManagerCompat.from(this).canPostPromotedNotifications(),
            wasDismissed = liveUpdateDismissed,
        )

    private fun buildNotification(
        intent: Intent,
        presentation: WorkoutNotificationPresentation,
    ): Notification {
        val phase = intent.getStringExtra(EXTRA_PHASE) ?: PHASE_READY
        val exerciseName =
            intent.getStringExtra(EXTRA_EXERCISE_NAME).orEmpty().ifEmpty {
                localized.getString(R.string.app_name)
            }
        val setLabel = intent.getStringExtra(EXTRA_SET_LABEL).orEmpty()
        val targetSummary = intent.getStringExtra(EXTRA_TARGET_SUMMARY).orEmpty()
        val suggestionSummary = intent.getStringExtra(EXTRA_SUGGESTION_SUMMARY)
        val completedSets = intent.getIntExtra(EXTRA_COMPLETED_SETS, 0)
        val totalSets = intent.getIntExtra(EXTRA_TOTAL_SETS, 0)
        val canCheckOff = intent.getBooleanExtra(EXTRA_CAN_CHECK_OFF, false)
        val endTimeMillis = intent.getLongExtra(EXTRA_END_TIME_MILLIS, 0L)

        val openAppIntent =
            Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
        val contentPending =
            PendingIntent.getActivity(
                this,
                0,
                openAppIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

        val title = if (setLabel.isNotBlank()) "$exerciseName · $setLabel" else exerciseName
        val progressText =
            if (totalSets > 0)
                localized.getString(R.string.notif_sets_progress, completedSets, totalSets)
            else ""

        val body =
            when (phase) {
                PHASE_RESTING ->
                    if (targetSummary.isNotBlank()) {
                        localized.getString(R.string.notif_resting_body, targetSummary)
                    } else {
                        localized.getString(R.string.notif_resting_short)
                    }
                PHASE_REST_FINISHED ->
                    if (targetSummary.isNotBlank()) {
                        localized.getString(R.string.notif_rest_finished_status, targetSummary)
                    } else {
                        localized.getString(R.string.workout_rest_finished)
                    }
                PHASE_WORKOUT_COMPLETE -> localized.getString(R.string.notif_workout_complete)
                else ->
                    if (targetSummary.isNotBlank()) {
                        localized.getString(R.string.notif_ready_body, targetSummary)
                    } else {
                        localized.getString(R.string.notif_ready_fallback)
                    }
            }
        val suggestion = suggestionSummary?.let {
            localized.getString(R.string.notif_suggestion, it)
        }
        // Each state has its own icon, because color alone does not tell them apart.
        val icon =
            when (phase) {
                PHASE_RESTING -> R.drawable.ic_notification_rest
                PHASE_REST_FINISHED -> R.drawable.ic_notification_rest_finished
                else -> R.drawable.ic_notification
            }

        val builder =
            NotificationCompat.Builder(this, CHANNEL_ONGOING_ID)
                .setSmallIcon(icon)
                .setContentTitle(title)
                .setContentText(listOfNotNull(body, suggestion).joinToString(" · "))
                // The expanded notification has room for a second line, so that the suggestion is
                // not cut off.
                .setStyle(
                    NotificationCompat.BigTextStyle()
                        .bigText(listOfNotNull(body, suggestion).joinToString("\n"))
                )
                .setSubText(progressText.ifBlank { null })
                .setContentIntent(contentPending)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setCategory(NotificationCompat.CATEGORY_WORKOUT)
                .setRequestPromotedOngoing(presentation.requestsPromotion)
                .setShortCriticalText(presentation.chipText)

        if (presentation.requestsPromotion) {
            builder.setDeleteIntent(serviceActionPending(6, ACTION_LIVE_UPDATE_DISMISSED))
        }

        if (phase == PHASE_RESTING && endTimeMillis > 0L) {
            builder
                .setShowWhen(true)
                .setWhen(endTimeMillis)
                .setUsesChronometer(true)
                .setChronometerCountDown(true)
        } else {
            builder.setShowWhen(false)
        }

        if (presentation.isColorized) {
            // The system picks a readable text color for the solid background.
            builder.setColor(GymThemeTokens.SolidGreen.toArgb()).setColorized(true)
        }

        workoutNotificationActions(phase, canCheckOff, hasSuggestion = suggestionSummary != null)
            .forEach { builder.addAction(it) }

        return builder.build()
    }

    private fun NotificationCompat.Builder.addAction(action: WorkoutNotificationAction) {
        when (action) {
            WorkoutNotificationAction.Extend15 ->
                addAction(0, "+15 s", serviceActionPending(1, ACTION_EXTEND_15))
            WorkoutNotificationAction.Extend30 ->
                addAction(0, "+30 s", serviceActionPending(2, ACTION_EXTEND_30))
            WorkoutNotificationAction.SkipRest ->
                addAction(
                    0,
                    localized.getString(R.string.workout_skip),
                    serviceActionPending(3, ACTION_SKIP_REST),
                )
            WorkoutNotificationAction.DismissFinished ->
                addAction(
                    0,
                    localized.getString(R.string.workout_dismiss),
                    serviceActionPending(4, ACTION_DISMISS_FINISHED),
                )
            WorkoutNotificationAction.UseSuggestion ->
                addAction(
                    0,
                    localized.getString(R.string.notif_use_suggestion),
                    serviceActionPending(7, ACTION_USE_SUGGESTION),
                )
            WorkoutNotificationAction.CheckOff ->
                addAction(
                    0,
                    localized.getString(R.string.notif_check_off),
                    serviceActionPending(5, ACTION_CHECK_OFF),
                )
        }
    }

    private fun finishedAlertOf(intent: Intent): RestNotificationSettings? {
        val sound = intent.getStringExtra(EXTRA_FINISHED_ALERT) ?: return null
        val file = intent.getStringExtra(EXTRA_CUSTOM_SOUND_FILE)
        return RestNotificationSettings(
            sound = RestNotificationSound.fromRaw(sound),
            customSound =
                file?.let {
                    CustomRestSound(it, intent.getStringExtra(EXTRA_CUSTOM_SOUND_TITLE) ?: it)
                },
        )
    }

    private fun postFinishedAlert(
        settings: RestNotificationSettings,
        title: String,
        target: String,
    ) {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val sound = settings.soundUri(this)
        sound?.let(::allowSystemToPlay)
        ensureSoundChannel(manager, settings, sound)
        // The next set can belong to another exercise, so its weight alone would be misleading.
        val next = listOf(title, target).filter { it.isNotBlank() }.joinToString(" · ")
        val text = localized.getString(R.string.notif_rest_finished_body, next)
        val alert =
            NotificationCompat.Builder(this, settings.channelId)
                .setSmallIcon(R.drawable.ic_notification)
                .setContentTitle(localized.getString(R.string.workout_rest_finished))
                .setContentText(text)
                .setAutoCancel(true)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .apply {
                    // A whole song would play on; the workout notification still shows the end.
                    if (settings.sound == RestNotificationSound.CUSTOM) {
                        setTimeoutAfter(CUSTOM_SOUND_MILLIS)
                    }
                }
                .build()
        manager.notify(ALERT_NOTIFICATION_ID, alert)
    }

    private val RestNotificationSettings.channelId
        get() =
            when (sound) {
                RestNotificationSound.STANDARD -> CHANNEL_ALERT_ID
                RestNotificationSound.CUSTOM -> CHANNEL_CUSTOM_ALERT_PREFIX + customSound?.fileName
                else -> "${CHANNEL_ALERT_ID}_${sound.rawValue}"
            }

    /**
     * Android fixes the sound of a channel when it is created, so each sound has its own. It is
     * created with its first alert, so that the system settings list only sounds that were used.
     */
    private fun ensureSoundChannel(
        manager: NotificationManager,
        settings: RestNotificationSettings,
        uri: Uri?,
    ) {
        if (manager.getNotificationChannel(settings.channelId) != null) return
        // The file of an earlier own sound is gone.
        manager.notificationChannels
            .filter { it.id.startsWith(CHANNEL_CUSTOM_ALERT_PREFIX) }
            .forEach { manager.deleteNotificationChannel(it.id) }
        val channel =
            NotificationChannel(
                    settings.channelId,
                    localized.getString(
                        R.string.notif_channel_alert_sound,
                        settings.title(settings.sound, localized),
                    ),
                    NotificationManager.IMPORTANCE_HIGH,
                )
                .apply {
                    setSound(uri, uri?.let { Notification.AUDIO_ATTRIBUTES_DEFAULT })
                    if (uri == null) enableVibration(false)
                }
        manager.createNotificationChannel(channel)
    }

    /** The system UI plays the sound, but only the app can read the copy of an own file. */
    private fun allowSystemToPlay(uri: Uri) {
        if (uri.authority != "$packageName.files") return
        runCatching {
            grantUriPermission(SYSTEM_UI, uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
    }

    private fun cancelFinishedAlert() {
        NotificationManagerCompat.from(this).cancel(ALERT_NOTIFICATION_ID)
    }

    private fun serviceActionPending(requestCode: Int, action: String): PendingIntent {
        val intent =
            Intent(this, WorkoutNotificationService::class.java).apply { this.action = action }
        return PendingIntent.getService(
            this,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun ensureChannels() {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        // An app cannot raise the importance of an existing channel, so the silent one is replaced.
        manager.deleteNotificationChannel(LEGACY_CHANNEL_ONGOING_ID)
        if (manager.getNotificationChannel(CHANNEL_ONGOING_ID) == null) {
            val ongoing =
                NotificationChannel(
                        CHANNEL_ONGOING_ID,
                        localized.getString(R.string.notif_channel_ongoing),
                        // Android can hide channels of low importance on the lock screen.
                        NotificationManager.IMPORTANCE_DEFAULT,
                    )
                    .apply {
                        setShowBadge(false)
                        setSound(null, null)
                        enableVibration(false)
                    }
            manager.createNotificationChannel(ongoing)
        }
        if (manager.getNotificationChannel(CHANNEL_ALERT_ID) == null) {
            val alert =
                NotificationChannel(
                    CHANNEL_ALERT_ID,
                    localized.getString(R.string.notif_channel_alert),
                    NotificationManager.IMPORTANCE_HIGH,
                )
            manager.createNotificationChannel(alert)
        }
    }

    companion object {
        private const val CHANNEL_ONGOING_ID = "workout_live"
        private const val LEGACY_CHANNEL_ONGOING_ID = "workout_ongoing"
        private const val CHANNEL_ALERT_ID = "rest_finished"
        private const val CHANNEL_CUSTOM_ALERT_PREFIX = "rest_finished_custom_"
        private const val CUSTOM_SOUND_MILLIS = 30_000L
        private const val SYSTEM_UI = "com.android.systemui"
        private const val NOTIFICATION_ID = 1001
        private const val ALERT_NOTIFICATION_ID = 1002

        const val ACTION_UPDATE = "at.leonhorner.justanothergymapp.ACTION_UPDATE"
        const val ACTION_STOP = "at.leonhorner.justanothergymapp.ACTION_STOP"
        const val ACTION_EXTEND_15 = "at.leonhorner.justanothergymapp.ACTION_EXTEND_15"
        const val ACTION_EXTEND_30 = "at.leonhorner.justanothergymapp.ACTION_EXTEND_30"
        const val ACTION_SKIP_REST = "at.leonhorner.justanothergymapp.ACTION_SKIP_REST"
        const val ACTION_DISMISS_FINISHED =
            "at.leonhorner.justanothergymapp.ACTION_DISMISS_FINISHED"
        const val ACTION_CHECK_OFF = "at.leonhorner.justanothergymapp.ACTION_CHECK_OFF"
        const val ACTION_USE_SUGGESTION = "at.leonhorner.justanothergymapp.ACTION_USE_SUGGESTION"
        const val ACTION_LIVE_UPDATE_DISMISSED =
            "at.leonhorner.justanothergymapp.ACTION_LIVE_UPDATE_DISMISSED"

        const val PHASE_READY = "ready"
        const val PHASE_RESTING = "resting"
        const val PHASE_REST_FINISHED = "restFinished"
        const val PHASE_WORKOUT_COMPLETE = "workoutComplete"

        const val EXTRA_PHASE = "phase"
        const val EXTRA_EXERCISE_NAME = "exerciseName"
        const val EXTRA_SET_LABEL = "setLabel"
        const val EXTRA_TARGET_SUMMARY = "targetSummary"
        const val EXTRA_SUGGESTION_SUMMARY = "suggestionSummary"
        const val EXTRA_COMPLETED_SETS = "completedSets"
        const val EXTRA_TOTAL_SETS = "totalSets"
        const val EXTRA_CAN_CHECK_OFF = "canCheckOff"
        const val EXTRA_END_TIME_MILLIS = "endTimeMillis"
        const val EXTRA_FINISHED_ALERT = "finishedAlert"
        const val EXTRA_CUSTOM_SOUND_FILE = "customSoundFile"
        const val EXTRA_CUSTOM_SOUND_TITLE = "customSoundTitle"

        /** Posts an alert with the sound of [finishedAlert] in addition, unless it is null. */
        fun update(
            context: Context,
            snapshot: WorkoutNotificationSnapshot,
            timerState: RestTimerState,
            finishedAlert: RestNotificationSettings? = null,
        ) {
            val phase =
                when {
                    timerState is RestTimerState.Running -> PHASE_RESTING
                    timerState is RestTimerState.Finished -> PHASE_REST_FINISHED
                    snapshot.isWorkoutComplete -> PHASE_WORKOUT_COMPLETE
                    else -> PHASE_READY
                }
            val endMillis = (timerState as? RestTimerState.Running)?.endTime?.toEpochMilli() ?: 0L
            val intent =
                Intent(context, WorkoutNotificationService::class.java).apply {
                    action = ACTION_UPDATE
                    putExtra(EXTRA_PHASE, phase)
                    putExtra(EXTRA_EXERCISE_NAME, snapshot.exerciseName)
                    putExtra(EXTRA_SET_LABEL, snapshot.setLabel)
                    putExtra(EXTRA_TARGET_SUMMARY, snapshot.targetSummary)
                    putExtra(EXTRA_SUGGESTION_SUMMARY, snapshot.suggestionSummary)
                    putExtra(EXTRA_COMPLETED_SETS, snapshot.completedSets)
                    putExtra(EXTRA_TOTAL_SETS, snapshot.totalSets)
                    putExtra(EXTRA_CAN_CHECK_OFF, snapshot.canCheckOff)
                    putExtra(EXTRA_END_TIME_MILLIS, endMillis)
                    putExtra(EXTRA_FINISHED_ALERT, finishedAlert?.sound?.rawValue)
                    putExtra(EXTRA_CUSTOM_SOUND_FILE, finishedAlert?.customSound?.fileName)
                    putExtra(EXTRA_CUSTOM_SOUND_TITLE, finishedAlert?.customSound?.title)
                }
            runCatching { context.startForegroundService(intent) }
        }

        fun stop(context: Context) {
            val intent =
                Intent(context, WorkoutNotificationService::class.java).apply {
                    action = ACTION_STOP
                }
            runCatching { context.startService(intent) }
        }
    }
}
