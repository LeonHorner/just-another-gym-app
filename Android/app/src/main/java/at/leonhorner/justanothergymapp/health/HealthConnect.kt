package at.leonhorner.justanothergymapp.health

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.activity.result.contract.ActivityResultContract
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.PermissionController
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.ActiveCaloriesBurnedRecord
import androidx.health.connect.client.records.ExerciseSessionRecord
import androidx.health.connect.client.records.Record
import androidx.health.connect.client.records.WeightRecord
import androidx.health.connect.client.records.metadata.Device
import androidx.health.connect.client.records.metadata.Metadata
import androidx.health.connect.client.request.ReadRecordsRequest
import androidx.health.connect.client.time.TimeRangeFilter
import androidx.health.connect.client.units.Energy
import androidx.health.connect.client.units.Mass
import at.leonhorner.justanothergymapp.core.health.HealthBodyWeight
import at.leonhorner.justanothergymapp.core.health.HealthRecordId
import at.leonhorner.justanothergymapp.core.health.HealthWorkout
import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import java.time.Instant
import java.time.ZoneId
import java.util.UUID
import kotlin.reflect.KClass

/** [HealthClient] for Health Connect, which keeps the records on the device. */
class HealthConnect(private val context: Context, private val now: () -> Instant = Instant::now) :
    HealthClient {
    private val client by lazy { HealthConnectClient.getOrCreate(context) }

    override fun availability(): HealthAvailability =
        when (HealthConnectClient.getSdkStatus(context)) {
            HealthConnectClient.SDK_AVAILABLE -> HealthAvailability.AVAILABLE
            HealthConnectClient.SDK_UNAVAILABLE_PROVIDER_UPDATE_REQUIRED ->
                HealthAvailability.NEEDS_INSTALL
            else -> HealthAvailability.UNSUPPORTED
        }

    override suspend fun allowedFeatures(): Set<HealthFeature> {
        val granted = client.permissionController.getGrantedPermissions()
        return HealthFeature.entries.filter { permission(it) in granted }.toSet()
    }

    override suspend fun write(workout: HealthWorkout) {
        val calories = workout.activeKilocalories
        val records =
            listOfNotNull(
                ExerciseSessionRecord(
                    startTime = workout.start,
                    startZoneOffset = offset(workout.start),
                    endTime = workout.end,
                    endZoneOffset = offset(workout.end),
                    metadata =
                        Metadata.activelyRecorded(
                            clientRecordId = workout.recordId,
                            clientRecordVersion = now().toEpochMilli(),
                            device = Device(type = Device.TYPE_PHONE),
                        ),
                    exerciseType = ExerciseSessionRecord.EXERCISE_TYPE_STRENGTH_TRAINING,
                    title = workout.title,
                ),
                calories?.let {
                    ActiveCaloriesBurnedRecord(
                        startTime = workout.start,
                        startZoneOffset = offset(workout.start),
                        endTime = workout.end,
                        endZoneOffset = offset(workout.end),
                        energy = Energy.kilocalories(it.toDouble()),
                        // Marks the value as not measured by a device.
                        metadata =
                            Metadata.manualEntry(
                                clientRecordId = caloriesId(workout.recordId),
                                clientRecordVersion = now().toEpochMilli(),
                            ),
                    )
                },
            )
        // A changed workout can have lost its estimate.
        if (calories == null) deleteCalories(workout.recordId)
        client.insertRecords(records)
    }

    override suspend fun deleteWorkout(sessionId: UUID) {
        val recordId = HealthRecordId.workout(sessionId)
        delete(ExerciseSessionRecord::class, recordId)
        deleteCalories(recordId)
    }

    private suspend fun deleteCalories(workoutRecordId: String) {
        // Without this permission the app has never written calories, or can no longer change them.
        if (HealthFeature.CALORIES in allowedFeatures()) {
            delete(ActiveCaloriesBurnedRecord::class, caloriesId(workoutRecordId))
        }
    }

    override suspend fun write(entry: BodyWeightEntry) {
        client.insertRecords(
            listOf(
                WeightRecord(
                    time = entry.measuredAt,
                    zoneOffset = offset(entry.measuredAt),
                    weight = Mass.kilograms(entry.weight),
                    metadata =
                        Metadata.manualEntry(
                            clientRecordId = HealthRecordId.bodyWeight(entry.id),
                            clientRecordVersion = now().toEpochMilli(),
                        ),
                )
            )
        )
    }

    override suspend fun deleteBodyWeight(entryId: UUID) =
        delete(WeightRecord::class, HealthRecordId.bodyWeight(entryId))

    override suspend fun bodyWeights(since: Instant): List<HealthBodyWeight> {
        val result = mutableListOf<HealthBodyWeight>()
        var page: String? = null
        do {
            val response =
                client.readRecords(
                    ReadRecordsRequest(
                        WeightRecord::class,
                        TimeRangeFilter.after(since),
                        pageToken = page,
                    )
                )
            result +=
                response.records.map { record ->
                    HealthBodyWeight(
                        id = uuid(record.metadata.id),
                        recordId = record.metadata.clientRecordId,
                        measuredAt = record.time,
                        weight = record.weight.inKilograms,
                    )
                }
            page = response.pageToken
        } while (!page.isNullOrEmpty())
        return result
    }

    private suspend fun delete(type: KClass<out Record>, clientRecordId: String) =
        client.deleteRecords(
            type,
            recordIdsList = emptyList(),
            clientRecordIdsList = listOf(clientRecordId),
        )

    private fun offset(time: Instant) = ZoneId.systemDefault().rules.getOffset(time)

    private fun caloriesId(workoutRecordId: String) = "$workoutRecordId.calories"

    companion object {
        private const val PROVIDER_PACKAGE = "com.google.android.apps.healthdata"

        fun permission(feature: HealthFeature): String =
            when (feature) {
                HealthFeature.WORKOUTS ->
                    HealthPermission.getWritePermission(ExerciseSessionRecord::class)
                HealthFeature.CALORIES ->
                    HealthPermission.getWritePermission(ActiveCaloriesBurnedRecord::class)
                HealthFeature.WRITE_BODY_WEIGHT ->
                    HealthPermission.getWritePermission(WeightRecord::class)
                HealthFeature.READ_BODY_WEIGHT ->
                    HealthPermission.getReadPermission(WeightRecord::class)
            }

        fun permissionContract(): ActivityResultContract<Set<String>, Set<String>> =
            PermissionController.createRequestPermissionResultContract()

        /** Opens the settings where the user changes the permissions of the app. */
        fun settingsIntent(): Intent = Intent(HealthConnectClient.ACTION_HEALTH_CONNECT_SETTINGS)

        /** Opens the store page where Health Connect is installed or updated. */
        fun installIntent(): Intent =
            Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$PROVIDER_PACKAGE"))

        /**
         * Ids of Health Connect are UUIDs in practice, but its documentation does not promise that.
         */
        private fun uuid(id: String): UUID = runCatching {
            UUID.fromString(id)
        }
            .getOrElse { UUID.nameUUIDFromBytes(id.toByteArray()) }
    }
}
