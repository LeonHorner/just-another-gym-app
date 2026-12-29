package at.leonhorner.justanothergymapp

import android.app.Application
import android.app.Notification
import android.app.NotificationManager
import android.content.Intent
import android.provider.Settings
import at.leonhorner.justanothergymapp.data.CustomRestSound
import at.leonhorner.justanothergymapp.data.CustomRestSounds
import at.leonhorner.justanothergymapp.data.RestNotificationSettings
import at.leonhorner.justanothergymapp.data.RestNotificationSound
import at.leonhorner.justanothergymapp.training.RestTimerContext
import at.leonhorner.justanothergymapp.training.RestTimerState
import at.leonhorner.justanothergymapp.training.WorkoutNotificationBridge
import at.leonhorner.justanothergymapp.training.WorkoutNotificationService
import at.leonhorner.justanothergymapp.training.WorkoutNotificationSnapshot
import java.io.File
import java.time.Instant
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

/** The workout notification as Android gets it, with its texts, icons and buttons. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "de-rDE-w360dp-h800dp-xhdpi")
class WorkoutNotificationServiceTests {
    private val context =
        RestTimerContext(exerciseName = "Bankdrücken", setLabel = "Satz 2/3", targetSummary = "")
    private val resting =
        RestTimerState.Running(
            context,
            endTime = Instant.ofEpochSecond(1_800_000_000),
            totalSeconds = 90,
        )
    private val finished = RestTimerState.Finished(context)
    private val snapshot =
        WorkoutNotificationSnapshot(
            exerciseName = "Bankdrücken · Langhantel",
            setLabel = "Satz 2/3",
            targetSummary = "82,5 kg × 8",
            suggestionSummary = "80 kg × 8",
            completedSets = 4,
            totalSets = 12,
            canCheckOff = true,
            isWorkoutComplete = false,
        )

    @After fun clearBridge() = WorkoutNotificationBridge.clear()

    private fun startService(intent: Intent) =
        Robolectric.buildService(WorkoutNotificationService::class.java, intent)
            .create()
            .startCommand(0, 1)
            .get()

    private fun notification(
        snapshot: WorkoutNotificationSnapshot,
        timer: RestTimerState,
    ): Notification {
        val application = RuntimeEnvironment.getApplication()
        WorkoutNotificationService.update(application, snapshot, timer)
        return shadowOf(startService(shadowOf(application).nextStartedService))
            .lastForegroundNotification
    }

    private val Notification.text
        get() = extras.getCharSequence(Notification.EXTRA_TEXT).toString()

    private val Notification.actionTitles
        get() = actions.map { it.title.toString() }

    @Test
    fun offersTheSuggestionWithItsValuesDuringARest() {
        val notification = notification(snapshot, resting)

        assertEquals("Pause · Nächster: 82,5 kg × 8 · Vorschlag: 80 kg × 8", notification.text)
        assertEquals(
            "Pause · Nächster: 82,5 kg × 8\nVorschlag: 80 kg × 8",
            notification.extras.getCharSequence(Notification.EXTRA_BIG_TEXT).toString(),
        )
        assertEquals(listOf("+15 s", "Vorschlag", "Abhaken"), notification.actionTitles)
    }

    @Test
    fun theAlertAtTheEndOfARestNamesTheNextExercise() {
        val alert = finishedAlerts(RestNotificationSound.STANDARD).single()
        assertEquals("Als Nächstes: Bankdrücken · Langhantel · 82,5 kg × 8", alert.text)
    }

    @Test
    fun onlyTheSilentAlertHasNoSoundAndNoVibration() {
        val standard = channel(finishedAlerts(RestNotificationSound.STANDARD).single())
        assertNotNull(standard.sound)

        val silent = channel(finishedAlerts(RestNotificationSound.SILENT).single())
        assertNull(silent.sound)
        assertFalse(silent.shouldVibrate())
        assertEquals(NotificationManager.IMPORTANCE_HIGH, silent.importance)
    }

    @Test
    fun everySoundOfTheAppHasAChannelThatPlaysItsFile() {
        val own =
            listOf(
                RestNotificationSound.BELL,
                RestNotificationSound.GONG,
                RestNotificationSound.BOXING,
                RestNotificationSound.WHISTLE,
                RestNotificationSound.COUNTDOWN,
                RestNotificationSound.SOFT,
            )
        val resolver = RuntimeEnvironment.getApplication().contentResolver
        own.forEach { sound ->
            val channel = channel(finishedAlerts(sound).last())
            assertEquals("rest_finished_${sound.rawValue}", channel.id)
            assertTrue(channel.sound.path!!.endsWith("/raw/rest_${sound.rawValue}"))
            resolver.openInputStream(channel.sound)!!.use { assertTrue(it.read() >= 0) }
        }
    }

    @Test
    fun withoutAnAlertOnlyTheWorkoutNotificationShowsTheEndOfTheRest() {
        assertEquals(emptyList<Notification>(), finishedAlerts(null))
    }

    private val notificationManager
        get() =
            RuntimeEnvironment.getApplication().getSystemService(NotificationManager::class.java)

    private fun channel(notification: Notification) =
        notificationManager.getNotificationChannel(notification.channelId)

    private fun finishedAlerts(sound: RestNotificationSound?) =
        alerts(sound?.let { RestNotificationSettings(sound = it) })

    @Test
    fun anOwnSoundHasAChannelForItsFileAndReplacesTheEarlierOne() {
        val application = RuntimeEnvironment.getApplication()
        val directory = CustomRestSounds.directory(application)
        directory.mkdirs()
        val ids =
            listOf("a.mp3" to "Airhorn", "b.mp3" to "Song").map { (file, title) ->
                File(directory, file).writeText(title)
                val settings =
                    RestNotificationSettings(
                        sound = RestNotificationSound.CUSTOM,
                        customSound = CustomRestSound(file, title),
                    )
                val alert = alerts(settings).last()
                val channel = channel(alert)
                assertEquals("Pausentimer-Hinweise: $title", channel.name)
                assertEquals("content", channel.sound.scheme)
                val content = application.contentResolver.openInputStream(channel.sound)!!
                assertEquals(title, content.use { it.readBytes().toString(Charsets.UTF_8) })
                assertEquals(30_000L, alert.timeoutAfter)
                channel.id
            }
        val remaining = notificationManager.notificationChannels.map { it.id }
        assertFalse(ids.first() in remaining)
        assertTrue(ids.last() in remaining)
    }

    @Test
    fun aMissingOwnFileFallsBackToTheDefaultSound() {
        val settings =
            RestNotificationSettings(
                sound = RestNotificationSound.CUSTOM,
                customSound = CustomRestSound("gone.mp3", "Gone"),
            )
        assertEquals(
            Settings.System.DEFAULT_NOTIFICATION_URI,
            channel(alerts(settings).single()).sound,
        )
    }

    private fun alerts(settings: RestNotificationSettings?): List<Notification> {
        val application = RuntimeEnvironment.getApplication()
        WorkoutNotificationService.update(application, snapshot, finished, finishedAlert = settings)
        startService(shadowOf(application).nextStartedService)
        return shadowOf(notificationManager).allNotifications.filter {
            it.channelId.startsWith("rest_finished")
        }
    }

    @Test
    fun keepsTheUsualButtonsWithoutASuggestion() {
        val notification = notification(snapshot.copy(suggestionSummary = null), resting)

        assertEquals("Pause · Nächster: 82,5 kg × 8", notification.text)
        assertEquals(listOf("+15 s", "Überspringen", "Abhaken"), notification.actionTitles)
    }

    @Test
    fun theSuggestionButtonReachesTheActiveWorkout() {
        var used = 0
        WorkoutNotificationBridge.onUseSuggestion = { used += 1 }

        val action = notification(snapshot, resting).actions[1]
        startService(shadowOf(action.actionIntent).savedIntent)

        assertEquals(1, used)
    }

    @Test
    fun restingFinishedAndReadyDifferInIconAndText() {
        val plain = snapshot.copy(suggestionSummary = null)
        val states = listOf(resting, finished, RestTimerState.Idle).map { notification(plain, it) }

        assertEquals(
            listOf(
                R.drawable.ic_notification_rest,
                R.drawable.ic_notification_rest_finished,
                R.drawable.ic_notification,
            ),
            states.map { it.smallIcon.resId },
        )
        assertEquals(
            listOf(
                "Pause · Nächster: 82,5 kg × 8",
                "Pause vorbei · Nächster: 82,5 kg × 8",
                "Bereit · 82,5 kg × 8",
            ),
            states.map { it.text },
        )
    }
}
