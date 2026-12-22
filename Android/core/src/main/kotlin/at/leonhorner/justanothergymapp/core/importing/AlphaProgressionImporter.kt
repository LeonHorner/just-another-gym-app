package at.leonhorner.justanothergymapp.core.importing

import at.leonhorner.justanothergymapp.core.export.BackupCodec
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightMath
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import java.nio.ByteBuffer
import java.nio.charset.Charset
import java.nio.charset.CodingErrorAction
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.time.format.DateTimeParseException
import java.util.Locale
import java.util.UUID
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.roundToInt

/** A single warning emitted during CSV parsing without aborting import. */
data class CSVImportWarning(
    val file: String,
    val lineNumber: Int,
    val message: String,
) {
    val id: String
        get() = "$file:$lineNumber:$message"
}

/** Identifies a single set row inside a preview session so warm-up proposals can be toggled by key. */
data class CSVSetKey(
    val sessionId: UUID,
    val exerciseIndex: Int,
    val setIndex: Int,
)

/** A first-set row proposed as a warm-up because its load is clearly lower than the following sets. */
data class ProposedWarmUp(
    val key: CSVSetKey,
    val exerciseName: String,
    val sessionDate: Instant,
    val firstWeight: Double,
    val followingWeight: Double,
)

/** Suggested pair of imported variants sharing the same exercise name that a user may merge. */
data class VariantMergeCandidate(
    val exerciseName: String,
    val primaryVariantId: UUID,
    val primaryEquipment: String,
    val secondaryVariantId: UUID,
    val secondaryEquipment: String,
) {
    val id: String
        get() = "$primaryVariantId->$secondaryVariantId"
}

/** Pure preview returned by [AlphaProgressionImporter.preview] before writing to storage. */
data class CSVImportPreview(
    val exercises: List<Exercise> = emptyList(),
    val variants: List<Variant> = emptyList(),
    val plans: List<Plan> = emptyList(),
    val sessions: List<WorkoutSession> = emptyList(),
    val proposedWarmUps: List<ProposedWarmUp> = emptyList(),
    val mergeCandidates: List<VariantMergeCandidate> = emptyList(),
    val warnings: List<CSVImportWarning> = emptyList(),
)

/** Identifies which of the three Alpha Progression CSV export files is being imported. */
enum class CSVFileKind(val rawValue: String) {
    plans("plans"),
    workouts("workouts"),
    customExercises("customExercises"),
}

/** Pure parser and preview builder for Alpha Progression's three semicolon-separated CSV exports. */
object AlphaProgressionImporter {
    private val windows1252: Charset = Charset.forName("windows-1252")
    private val isoLatin1: Charset = Charsets.ISO_8859_1

    private val dateTimePatterns: List<DateTimeFormatter> = listOf(
        "yyyy-MM-dd, H:mm",
        "yyyy-MM-dd, HH:mm",
        "yyyy-MM-dd H:mm",
        "yyyy-MM-dd HH:mm",
        "dd.MM.yyyy, H:mm",
        "dd.MM.yyyy, HH:mm",
        "dd.MM.yyyy H:mm",
        "dd.MM.yyyy HH:mm",
        "dd.MM.yy H:mm",
        "dd.MM.yy HH:mm",
        "MM/dd/yyyy H:mm",
        "MM/dd/yyyy HH:mm",
    ).map { DateTimeFormatter.ofPattern(it, Locale.US) }

    private val dateOnlyPatterns: List<DateTimeFormatter> = listOf(
        "yyyy-MM-dd",
        "dd.MM.yyyy",
        "dd.MM.yy",
        "MM/dd/yyyy",
    ).map { DateTimeFormatter.ofPattern(it, Locale.US) }

    /**
     * Decodes raw CSV bytes across common encodings (UTF-8 with optional BOM, BOM-tagged UTF-16,
     * Windows-1252, ISO-Latin-1). Only tries UTF-16 when an explicit UTF-16 BOM is present so
     * even-length Latin-1 bytes never decode as garbage CJK characters.
     */
    fun decodeCSVData(data: ByteArray): String? {
        if (data.isEmpty()) return null
        val b0 = data[0].toInt() and 0xFF
        val b1 = if (data.size >= 2) data[1].toInt() and 0xFF else -1
        val candidates = if (data.size >= 2 && ((b0 == 0xFF && b1 == 0xFE) || (b0 == 0xFE && b1 == 0xFF))) {
            listOf(Charsets.UTF_16)
        } else {
            listOf(Charsets.UTF_8, windows1252, isoLatin1)
        }

        for (charset in candidates) {
            val decoded = tryDecodeStrict(data, charset) ?: continue
            val stripped = if (decoded.startsWith('\uFEFF')) decoded.substring(1) else decoded
            return if (stripped.trim().isNotEmpty()) stripped else null
        }
        return null
    }

    private fun tryDecodeStrict(data: ByteArray, charset: Charset): String? = try {
        val decoder = charset.newDecoder()
            .onMalformedInput(CodingErrorAction.REPORT)
            .onUnmappableCharacter(CodingErrorAction.REPORT)
        decoder.decode(ByteBuffer.wrap(data)).toString()
    } catch (_: Exception) {
        null
    }

    /** Best-effort detection of which Alpha Progression CSV export [csv] represents. */
    fun detectFileKind(csv: String): CSVFileKind? {
        val nonEmptyLines = normalizedLines(csv)
            .map { it.trim() }
            .filter { it.isNotEmpty() }
        val firstLine = nonEmptyLines.firstOrNull() ?: return null
        val firstCols = splitSemicolonRow(firstLine)

        // 1. Custom exercises table header (NAME;EQUIPMENT;MUSKEL;...)
        if (firstCols.size >= 2 && firstCols[0].uppercase(Locale.US) == "NAME") {
            val upperJoined = firstCols.joinToString(";") { it.uppercase(Locale.US) }
            if (firstCols[1].uppercase(Locale.US).contains("EQUIP") ||
                upperJoined.contains("MUSKEL") ||
                upperJoined.contains("MUSCLE")
            ) {
                return CSVFileKind.customExercises
            }
        }

        // 2. Workouts export markers
        nonEmptyLines.forEachIndexed { idx, line ->
            val cols = splitSemicolonRow(line)
            val first = cols[0]
            if (first == "#" && cols.size >= 3) return CSVFileKind.workouts
            if (first.startsWith("Day ·") || first.startsWith("Tag ·")) return CSVFileKind.workouts
            if (!isNumberedExerciseLine(first) &&
                first.contains(" · ") &&
                (first.contains("Woche ", ignoreCase = true) || first.contains("Week ", ignoreCase = true))
            ) {
                return CSVFileKind.workouts
            }
            if (isWorkoutTitleLookahead(idx, nonEmptyLines, first, cols)) return CSVFileKind.workouts
        }

        // 3. Plans export markers
        var hasNumberedExercise = false
        for (line in nonEmptyLines) {
            val cols = splitSemicolonRow(line)
            val first = cols[0]
            if (parsePlanDayHeader(first) != null) return CSVFileKind.plans
            if (parseLeadingCount(first, listOf("sätze", "satz", "sets", "set")) != null) return CSVFileKind.plans
            if (isNumberedExerciseLine(first)) hasNumberedExercise = true
        }
        if (firstCols.size >= 2 && parseFlexibleDate(firstCols[1]) != null && hasNumberedExercise) {
            return CSVFileKind.plans
        }
        return null
    }

    /**
     * Parses any combination of the three optional CSV files and builds a preview model.
     * Imported variants default to [GymAvailability.selectedGyms] with empty `gymIds` (unassigned).
     * The export has no time zone; [zone] is the zone its dates and times are read in.
     */
    fun preview(
        plansCSV: String? = null,
        workoutsCSV: String? = null,
        customExercisesCSV: String? = null,
        fallbackDate: Instant = Instant.EPOCH,
        zone: ZoneId = ZoneOffset.UTC,
    ): CSVImportPreview {
        val builder = ImportBuilder()
        if (!customExercisesCSV.isNullOrEmpty()) {
            parseCustomExercises(customExercisesCSV, builder)
        }
        if (!plansCSV.isNullOrEmpty()) {
            parsePlans(plansCSV, fallbackDate, zone, builder)
        }
        if (!workoutsCSV.isNullOrEmpty()) {
            parseWorkouts(workoutsCSV, fallbackDate, zone, builder)
        }

        val mergeCandidates = computeMergeCandidates(builder.exercises, builder.variants)
        return CSVImportPreview(
            exercises = builder.exercises.toList(),
            variants = builder.variants.toList(),
            plans = builder.plans.toList(),
            sessions = builder.sessions.toList(),
            proposedWarmUps = builder.proposedWarmUps.toList(),
            mergeCandidates = mergeCandidates,
            warnings = builder.warnings.toList(),
        )
    }

    /**
     * Applies the user's confirmed warm-up selections and optional variant merges
     * (mapping `secondaryVariantId -> primaryVariantId`) into a clean [GymDataSnapshot].
     */
    fun finalizeImport(
        preview: CSVImportPreview,
        confirmedWarmUpKeys: Set<CSVSetKey>,
        variantMerges: Map<UUID, UUID> = emptyMap(),
        weightUnit: WeightUnit = WeightUnit.kg,
    ): GymDataSnapshot {
        val sessions = preview.sessions.map { session ->
            val updatedExercises = session.exercises.mapIndexed { exIndex, sessionEx ->
                val targetVariantId = resolveMergeTarget(sessionEx.variantId, variantMerges)
                val updatedSets = sessionEx.sets.mapIndexed { setIndex, set ->
                    val key = CSVSetKey(session.id, exIndex, setIndex)
                    if (key in confirmedWarmUpKeys) set.copy(type = SetType.warmUp) else set
                }
                sessionEx.copy(variantId = targetVariantId, sets = updatedSets)
            }
            session.copy(exercises = updatedExercises)
        }

        val removedVariantIds = variantMerges.keys
        val variants = preview.variants.filter { it.id !in removedVariantIds }

        return GymDataSnapshot(
            weightUnit = weightUnit,
            gyms = emptyList(),
            exercises = preview.exercises,
            variants = variants,
            plans = preview.plans,
            sessions = sessions,
        )
    }

    /** Parses a single CSV line using semicolon separators and optional double-quoted fields. */
    fun splitSemicolonRow(rawLine: String): List<String> {
        val fields = mutableListOf<String>()
        val current = StringBuilder()
        var inQuotes = false
        var i = 0
        while (i < rawLine.length) {
            val ch = rawLine[i]
            if (ch == '"') {
                if (inQuotes && i + 1 < rawLine.length && rawLine[i + 1] == '"') {
                    current.append('"')
                    i += 2
                    continue
                }
                inQuotes = !inQuotes
            } else if (ch == ';' && !inQuotes) {
                fields.add(current.toString().trim())
                current.setLength(0)
            } else {
                current.append(ch)
            }
            i += 1
        }
        fields.add(current.toString().trim())
        return fields
    }

    /**
     * Parses an Alpha Progression weight string into `(WeightKind, numericValue)`.
     * Plain number → `absolute`, `+x` → `added`, `-x` → `assisted`, `+0` → `bodyweight`.
     */
    fun parseWeight(raw: String): Pair<WeightKind, Double>? {
        val trimmed = raw.trim()
        if (trimmed.isEmpty()) return null
        return when {
            trimmed.startsWith("+") -> {
                val parsed = parseDecimal(trimmed.substring(1)) ?: return null
                val kind = if (WeightMath.areEqual(parsed, 0.0)) WeightKind.bodyweight else WeightKind.added
                kind to abs(parsed)
            }
            trimmed.startsWith("-") -> {
                val parsed = parseDecimal(trimmed.substring(1)) ?: return null
                WeightKind.assisted to abs(parsed)
            }
            else -> {
                val parsed = parseDecimal(trimmed) ?: return null
                WeightKind.absolute to max(0.0, parsed)
            }
        }
    }

    /** Parses German duration strings such as `1:46 Std.`, `59 Min.`, or `1 Std.` into seconds. */
    fun parseDurationSeconds(raw: String): Int? {
        val cleaned = raw.replace("\"", "").trim()
        if (cleaned.isEmpty()) return null
        val tokens = cleaned.split(' ').filter { it.isNotEmpty() }
        val first = tokens.firstOrNull() ?: return null
        val unit = tokens.drop(1).joinToString(" ").lowercase(Locale.US)

        if (first.contains(':')) {
            val parts = first.split(':').mapNotNull { it.toIntOrNull() }
            if (parts.size != 2) return null
            return parts[0] * 3600 + parts[1] * 60
        }
        val value = first.toIntOrNull() ?: return null
        return when {
            unit.startsWith("std") || unit.startsWith("h") -> value * 3600
            unit.startsWith("min") || unit.startsWith("m") -> value * 60
            else -> null
        }
    }

    /** Parses a decimal number accepting either comma (`,`) or dot (`.`) as the decimal separator. */
    fun parseDecimal(raw: String): Double? {
        val normalized = raw.trim().replace(',', '.')
        if (normalized.isEmpty()) return null
        return normalized.toDoubleOrNull()?.takeIf { it.isFinite() }
    }

    private class ImportBuilder {
        val exercises = mutableListOf<Exercise>()
        val variants = mutableListOf<Variant>()
        val plans = mutableListOf<Plan>()
        val sessions = mutableListOf<WorkoutSession>()
        val proposedWarmUps = mutableListOf<ProposedWarmUp>()
        val warnings = mutableListOf<CSVImportWarning>()

        private val exerciseIndexByKey = HashMap<String, Int>()
        private val variantIndexByKey = HashMap<String, Int>()

        fun upsertExercise(
            name: String,
            primaryMuscles: List<String> = emptyList(),
            secondaryMuscles: List<String> = emptyList(),
        ): UUID {
            val trimmedName = name.trim()
            val key = trimmedName.lowercase(Locale.US)
            val existingIndex = exerciseIndexByKey[key]
            if (existingIndex != null) {
                var current = exercises[existingIndex]
                if (current.primaryMuscles.isEmpty() && primaryMuscles.isNotEmpty()) {
                    current = current.copy(primaryMuscles = primaryMuscles)
                }
                if (current.secondaryMuscles.isEmpty() && secondaryMuscles.isNotEmpty()) {
                    current = current.copy(secondaryMuscles = secondaryMuscles)
                }
                exercises[existingIndex] = current
                return current.id
            }
            val exercise = Exercise(
                name = trimmedName,
                primaryMuscles = primaryMuscles,
                secondaryMuscles = secondaryMuscles,
            )
            exerciseIndexByKey[key] = exercises.size
            exercises.add(exercise)
            return exercise.id
        }

        fun upsertVariant(
            exerciseId: UUID,
            exerciseName: String,
            equipment: String,
            weightKind: WeightKind = WeightKind.absolute,
            settings: String? = null,
        ): UUID {
            val normalizedEquip = equipment.trim()
            val key = "${exerciseName.lowercase(Locale.US)}::${normalizedEquip.lowercase(Locale.US)}"
            val existingIndex = variantIndexByKey[key]
            if (existingIndex != null) {
                var current = variants[existingIndex]
                if (current.weightKind == WeightKind.absolute && weightKind != WeightKind.absolute) {
                    current = current.copy(weightKind = weightKind)
                }
                if (!settings.isNullOrEmpty() && current.settings.isEmpty()) {
                    current = current.copy(settings = settings)
                }
                variants[existingIndex] = current
                return current.id
            }
            val variant = Variant(
                exerciseId = exerciseId,
                gymAvailability = GymAvailability.selectedGyms,
                gymIds = emptyList(),
                equipment = normalizedEquip.ifEmpty { "Standard" },
                weightKind = weightKind,
                weightStep = 2.5,
                settings = settings ?: "",
            )
            variantIndexByKey[key] = variants.size
            variants.add(variant)
            return variant.id
        }

        fun appendNote(note: String, variantId: UUID) {
            if (note.isEmpty()) return
            val index = variants.indexOfFirst { it.id == variantId }
            if (index >= 0 && variants[index].settings.isEmpty()) {
                variants[index] = variants[index].copy(settings = note)
            }
        }

        fun setWeightKind(kind: WeightKind, variantId: UUID) {
            if (kind == WeightKind.absolute) return
            val index = variants.indexOfFirst { it.id == variantId }
            if (index >= 0) {
                variants[index] = variants[index].copy(weightKind = kind)
            }
        }
    }

    private fun normalizedLines(csv: String): List<String> {
        val stripped = if (csv.startsWith('\uFEFF')) csv.substring(1) else csv
        return stripped.replace("\r\n", "\n").replace("\r", "\n").split('\n')
    }

    private fun cleanNote(raw: String): String =
        raw.replace("<br/>", "\n", ignoreCase = true)
            .replace("<br />", "\n", ignoreCase = true)
            .replace("<br>", "\n", ignoreCase = true)
            .trim()

    private fun parseCustomExercises(csv: String, builder: ImportBuilder) {
        normalizedLines(csv).forEachIndexed { offset, rawLine ->
            val lineNo = offset + 1
            val trimmed = rawLine.trim()
            if (trimmed.isEmpty()) return@forEachIndexed
            val cols = splitSemicolonRow(trimmed)
            if (cols.firstOrNull()?.uppercase(Locale.US) == "NAME") return@forEachIndexed
            if (cols.size < 2 || cols[0].isEmpty()) {
                builder.warnings.add(CSVImportWarning("custom_exercises", lineNo, "Unrecognized row: $trimmed"))
                return@forEachIndexed
            }

            val name = cols[0]
            val equipment = cols[1]
            val primary = if (cols.size > 2) cols[2].split(',').map { it.trim() }.filter { it.isNotEmpty() } else emptyList()
            val secondary = if (cols.size > 3) cols[3].split(',').map { it.trim() }.filter { it.isNotEmpty() } else emptyList()
            val note = if (cols.size > 7) cleanNote(cols[7]) else ""

            val exId = builder.upsertExercise(name, primary, secondary)
            builder.upsertVariant(exId, name, equipment, settings = note)
        }
    }

    private fun parsePlans(csv: String, fallbackDate: Instant, zone: ZoneId, builder: ImportBuilder) {
        val lines = normalizedLines(csv)
        var currentPlanName: String? = null
        var currentPlanDate: Instant = fallbackDate
        val currentDays = mutableListOf<TrainingDay>()
        var currentDay: TrainingDay? = null
        var pendingExerciseId: UUID? = null
        var pendingSets = 3
        var pendingSuperset: Int? = null

        fun flushExercise() {
            val exId = pendingExerciseId ?: return
            val day = currentDay ?: return
            currentDay = day.copy(
                exercises = day.exercises + PlanExercise(
                    exerciseId = exId,
                    sets = max(1, pendingSets),
                    repRange = RepRange.HYPERTROPHY,
                    supersetGroup = pendingSuperset,
                ),
            )
            pendingExerciseId = null
            pendingSets = 3
            pendingSuperset = null
        }

        fun flushDay() {
            flushExercise()
            currentDay?.let { currentDays.add(it) }
            currentDay = null
        }

        fun flushPlan() {
            flushDay()
            val name = currentPlanName ?: return
            val version = PlanVersion(
                createdAt = currentPlanDate,
                reason = "Imported from CSV",
                days = currentDays.toList(),
            )
            builder.plans.add(Plan(name = name, versions = listOf(version)))
            currentPlanName = null
            currentDays.clear()
        }

        lines.forEachIndexed { offset, rawLine ->
            val lineNo = offset + 1
            val trimmed = rawLine.trim()
            if (trimmed.isEmpty()) return@forEachIndexed
            val cols = splitSemicolonRow(trimmed)
            val unquoted = cols[0].trim()

            parsePlanDayHeader(unquoted)?.let { dayName ->
                flushDay()
                currentDay = TrainingDay(name = dayName)
                return@forEachIndexed
            }

            if (isNumberedExerciseLine(unquoted)) {
                flushExercise()
                val parsed = parseExerciseHeader(unquoted)
                val exId = builder.upsertExercise(parsed.name)
                builder.upsertVariant(exId, parsed.name, parsed.equipment)
                pendingExerciseId = exId
                pendingSuperset = parsed.supersetGroup
                return@forEachIndexed
            }

            parseLeadingCount(unquoted, listOf("sätze", "satz", "sets", "set"))?.let { sets ->
                pendingSets = sets
                return@forEachIndexed
            }

            parsePlanRepRange(unquoted)?.let { repRange ->
                val exId = pendingExerciseId
                val day = currentDay
                if (exId != null && day != null) {
                    currentDay = day.copy(
                        exercises = day.exercises + PlanExercise(
                            exerciseId = exId,
                            sets = max(1, pendingSets),
                            repRange = repRange,
                            supersetGroup = pendingSuperset,
                        ),
                    )
                    pendingExerciseId = null
                    pendingSets = 3
                    pendingSuperset = null
                }
                return@forEachIndexed
            }

            if (cols.size >= 2 && unquoted.isNotEmpty()) {
                flushPlan()
                currentPlanName = unquoted
                currentPlanDate = parseFlexibleDate(cols[1], zone) ?: fallbackDate
                return@forEachIndexed
            }

            builder.warnings.add(CSVImportWarning("plans", lineNo, "Skipped unrecognized line: $trimmed"))
        }

        flushPlan()
    }

    private fun parseWorkouts(csv: String, fallbackDate: Instant, zone: ZoneId, builder: ImportBuilder) {
        val lines = normalizedLines(csv)

        data class PendingExercise(
            val variantId: UUID,
            val name: String,
            val supersetGroup: Int?,
            var note: String?,
            val sets: MutableList<WorkoutSet>,
        )

        var currentDate: Instant? = null
        var currentDuration: Int? = null
        var currentHeaderLine = 0
        val currentExercises = mutableListOf<PendingExercise>()
        var activeSessionId: UUID? = null
        var inSetTable = false
        var activeTableIsCardio = false
        var activeTableHasRIR = false

        fun flushSession() {
            val sessionId = activeSessionId ?: return
            if (currentDate == null) {
                builder.warnings.add(
                    CSVImportWarning(
                        "workouts",
                        currentHeaderLine,
                        "Workout without a readable date; the import date is used",
                    ),
                )
            }
            val sessionDate = currentDate ?: fallbackDate
            val finalizedExercises = currentExercises.mapIndexed { exIndex, pending ->
                if (pending.sets.size >= 2) {
                    val w0 = pending.sets[0].weight
                    val w1 = pending.sets[1].weight
                    if (w0 != null && w1 != null && w0 > 0.0 && w1 > 0.0 && w0 < w1 * 0.75) {
                        val key = CSVSetKey(sessionId, exIndex, 0)
                        builder.proposedWarmUps.add(
                            ProposedWarmUp(key, pending.name, sessionDate, w0, w1),
                        )
                    }
                }
                SessionExercise(
                    variantId = pending.variantId,
                    supersetGroup = pending.supersetGroup,
                    note = pending.note,
                    sets = pending.sets.toList(),
                )
            }

            builder.sessions.add(
                WorkoutSession(
                    id = sessionId,
                    planVersionId = null,
                    trainingDayId = null,
                    gymId = null,
                    startedAt = sessionDate,
                    durationSeconds = currentDuration,
                    exercises = finalizedExercises,
                ),
            )
            activeSessionId = null
            currentExercises.clear()
            currentDuration = null
            inSetTable = false
            activeTableIsCardio = false
            activeTableHasRIR = false
        }

        lines.forEachIndexed { offset, rawLine ->
            val lineNo = offset + 1
            val trimmed = rawLine.trim()
            if (trimmed.isEmpty()) return@forEachIndexed
            val cols = splitSemicolonRow(trimmed)
            val first = cols[0]

            if (isWorkoutSessionHeader(offset, lines, first, cols)) {
                flushSession()
                activeSessionId = UUID.randomUUID()
                currentHeaderLine = lineNo
                currentDate = cols.drop(1).firstNotNullOfOrNull { parseFlexibleDate(it, zone) }
                currentDuration = cols.drop(1).firstNotNullOfOrNull { parseDurationSeconds(it) }
                inSetTable = false
                activeTableIsCardio = false
                activeTableHasRIR = false
                return@forEachIndexed
            }

            if (first == "#") {
                inSetTable = true
                val upperCols = cols.map { it.uppercase(Locale.US) }
                activeTableIsCardio = upperCols.any { it == "KM" || it == "MI" || it.startsWith("MIN") }
                activeTableHasRIR = cols.size >= 4 && upperCols[3] == "RIR"
                return@forEachIndexed
            }

            if (first.toIntOrNull() != null && cols.size >= 3 && activeSessionId != null && currentExercises.isNotEmpty()) {
                val last = currentExercises.last()
                val parsedRIR = if (activeTableHasRIR && cols.size >= 4) {
                    cols[3].toIntOrNull()?.takeIf { it in 0..10 }
                } else {
                    null
                }

                val cardioDistance = if (activeTableIsCardio) parseDecimal(cols[1]) else null
                val cardioMinutes = if (activeTableIsCardio) parseDecimal(cols[2]) else null
                val reps = cols[2].toIntOrNull()
                val parsedWeight = parseWeight(cols[1])

                when {
                    activeTableIsCardio && cardioDistance != null && cardioMinutes != null -> {
                        last.sets.add(
                            WorkoutSet(
                                type = SetType.working,
                                distanceMeters = WeightMath.normalized(cardioDistance * 1000.0),
                                durationSeconds = (cardioMinutes * 60.0).roundToInt(),
                            ),
                        )
                    }
                    !activeTableIsCardio && (cols[1].isEmpty() || cols[1] == "-") && reps != null -> {
                        builder.setWeightKind(WeightKind.bodyweight, last.variantId)
                        last.sets.add(WorkoutSet(type = SetType.working, weight = null, reps = reps, rir = parsedRIR))
                    }
                    parsedWeight != null && reps != null -> {
                        builder.setWeightKind(parsedWeight.first, last.variantId)
                        val weightValue = if (parsedWeight.first == WeightKind.bodyweight) null else parsedWeight.second
                        last.sets.add(WorkoutSet(type = SetType.working, weight = weightValue, reps = reps, rir = parsedRIR))
                    }
                    else -> {
                        val fallbackDist = parseDecimal(cols[1])
                        val fallbackMin = parseDecimal(cols[2])
                        if (fallbackDist != null && fallbackMin != null) {
                            last.sets.add(
                                WorkoutSet(
                                    type = SetType.working,
                                    distanceMeters = WeightMath.normalized(fallbackDist * 1000.0),
                                    durationSeconds = (fallbackMin * 60.0).roundToInt(),
                                ),
                            )
                        } else {
                            builder.warnings.add(CSVImportWarning("workouts", lineNo, "Malformed set row: $trimmed"))
                        }
                    }
                }
                return@forEachIndexed
            }

            if (activeSessionId != null && currentExercises.isEmpty()) {
                parseFlexibleDate(first, zone)?.let { date ->
                    currentDate = date
                    return@forEachIndexed
                }
                parseDurationSeconds(first)?.let { seconds ->
                    currentDuration = seconds
                    return@forEachIndexed
                }
            }

            if (isNumberedExerciseLine(first) && activeSessionId != null) {
                val parsed = parseExerciseHeader(first)
                val exId = builder.upsertExercise(parsed.name)
                val varId = builder.upsertVariant(exId, parsed.name, parsed.equipment)
                currentExercises.add(
                    PendingExercise(
                        variantId = varId,
                        name = parsed.name,
                        supersetGroup = parsed.supersetGroup,
                        note = null,
                        sets = mutableListOf(),
                    ),
                )
                inSetTable = false
                activeTableIsCardio = false
                activeTableHasRIR = false
                return@forEachIndexed
            }

            if (activeSessionId != null && currentExercises.isNotEmpty() && !inSetTable && cols.size == 1) {
                val note = cleanNote(first)
                if (note.isNotEmpty()) {
                    val last = currentExercises.last()
                    last.note = note
                    builder.appendNote(note, last.variantId)
                }
                return@forEachIndexed
            }

            builder.warnings.add(CSVImportWarning("workouts", lineNo, "Skipped unrecognized line: $trimmed"))
        }

        flushSession()
    }

    private fun isWorkoutSessionHeader(
        lineIndex: Int,
        lines: List<String>,
        first: String,
        cols: List<String>,
    ): Boolean {
        if (first.startsWith("Day ·") || first.startsWith("Tag ·")) return true
        if (!isNumberedExerciseLine(first) &&
            first.contains(" · ") &&
            (first.contains("Woche ", ignoreCase = true) ||
                first.contains("Week ", ignoreCase = true) ||
                first.contains("Tag ", ignoreCase = true) ||
                first.contains("Day ", ignoreCase = true))
        ) {
            return true
        }
        if (cols.size >= 2 && isCustomWorkoutTitle(first) && parseFlexibleDate(cols[1]) != null) return true
        return isWorkoutTitleLookahead(lineIndex, lines, first, cols)
    }

    private fun isCustomWorkoutTitle(first: String): Boolean =
        first.isNotEmpty() &&
            first != "#" &&
            !isNumberedExerciseLine(first) &&
            first.toIntOrNull() == null &&
            parseFlexibleDate(first) == null &&
            parseDurationSeconds(first) == null

    private fun isWorkoutTitleLookahead(
        lineIndex: Int,
        lines: List<String>,
        first: String,
        cols: List<String>,
    ): Boolean {
        if (cols.size != 1 || !isCustomWorkoutTitle(first)) return false

        var nextIdx = lineIndex + 1
        while (nextIdx < lines.size) {
            val candidate = lines[nextIdx].trim()
            if (candidate.isEmpty()) {
                nextIdx += 1
                continue
            }
            val nextFirst = splitSemicolonRow(candidate).firstOrNull() ?: return false
            return parseFlexibleDate(nextFirst) != null
        }
        return false
    }

    private fun parsePlanDayHeader(line: String): String? {
        val trimmed = line.trim()
        if (!trimmed.startsWith("Day ") && !trimmed.startsWith("Tag ")) return null
        if (trimmed.contains("·")) {
            val parts = trimmed.split("·").map { it.trim() }
            val dayName = parts.drop(1).joinToString(" · ")
            return dayName.ifEmpty { trimmed }
        }
        val remainder = trimmed.substring(4).trim()
        if (remainder.isNotEmpty() && remainder.all { it.isDigit() }) {
            return trimmed
        }
        return null
    }

    private fun parsePlanRepRange(line: String): RepRange? {
        val lower = line.lowercase(Locale.US).trim()
        if (!lower.contains("wdh") && !lower.contains("rep")) return null
        val firstToken = lower.split(' ').firstOrNull() ?: return null
        val token = firstToken.replace('–', '-').replace('—', '-')
        if (token.contains('-')) {
            val bounds = token.split('-').mapNotNull { it.toIntOrNull() }
            if (bounds.size == 2 && bounds[0] > 0 && bounds[1] >= bounds[0]) {
                return RepRange(min = bounds[0], max = bounds[1])
            }
        }
        val reps = token.toIntOrNull()
        if (reps != null && reps > 0) {
            return RepRange.preset(reps)
        }
        return null
    }

    private fun isNumberedExerciseLine(line: String): Boolean {
        val dotIndex = line.indexOf('.')
        if (dotIndex <= 0 || dotIndex + 1 >= line.length) return false
        val prefix = line.substring(0, dotIndex)
        return prefix.all { it.isDigit() } && line[dotIndex + 1] == ' '
    }

    private data class ParsedExerciseHeader(
        val name: String,
        val equipment: String,
        val supersetGroup: Int?,
    )

    private fun parseExerciseHeader(line: String): ParsedExerciseHeader {
        val dotIndex = line.indexOf('.')
        val withoutIndex = if (dotIndex >= 0) line.substring(dotIndex + 1).trim() else line
        val segments = withoutIndex.split('·').map { it.trim() }.filter { it.isNotEmpty() }
        val name = segments.firstOrNull() ?: withoutIndex
        val equipment = if (segments.size >= 2) segments[1] else "Standard"
        var superset: Int? = null
        for (seg in segments.drop(2)) {
            if (seg.lowercase(Locale.US).startsWith("superset")) {
                val digits = seg.filter { it.isDigit() }
                superset = digits.toIntOrNull()
            }
        }
        return ParsedExerciseHeader(name, equipment, superset)
    }

    private fun parseLeadingCount(line: String, keywords: List<String>): Int? {
        val lower = line.lowercase(Locale.US)
        if (keywords.none { lower.contains(it) }) return null
        val first = lower.split(' ').firstOrNull() ?: return null
        return first.toIntOrNull()
    }

    private fun parseFlexibleDate(raw: String, zone: ZoneId = ZoneOffset.UTC): Instant? {
        var cleaned = raw.replace("\"", "").trim()
        // German exports append "Uhr" to the time ("2026-01-15 8:05 Uhr").
        if (cleaned.endsWith(" Uhr", ignoreCase = true)) cleaned = cleaned.dropLast(4).trim()
        if (cleaned.isEmpty()) return null
        for (formatter in dateTimePatterns) {
            try {
                return LocalDateTime.parse(cleaned, formatter).atZone(zone).toInstant()
            } catch (_: DateTimeParseException) {
            }
        }
        for (formatter in dateOnlyPatterns) {
            try {
                return LocalDate.parse(cleaned, formatter).atStartOfDay(zone).toInstant()
            } catch (_: DateTimeParseException) {
            }
        }
        return BackupCodec.parseISO8601(cleaned)
    }

    private fun computeMergeCandidates(
        exercises: List<Exercise>,
        variants: List<Variant>,
    ): List<VariantMergeCandidate> {
        val candidates = mutableListOf<VariantMergeCandidate>()
        for (exercise in exercises) {
            val matching = variants.filter { it.exerciseId == exercise.id }
            if (matching.size < 2) continue
            val primary = matching[0]
            for (secondary in matching.drop(1)) {
                candidates.add(
                    VariantMergeCandidate(
                        exerciseName = exercise.name,
                        primaryVariantId = primary.id,
                        primaryEquipment = primary.equipment,
                        secondaryVariantId = secondary.id,
                        secondaryEquipment = secondary.equipment,
                    ),
                )
            }
        }
        return candidates
    }

    private fun resolveMergeTarget(id: UUID, merges: Map<UUID, UUID>): UUID {
        var current = id
        val visited = HashSet<UUID>()
        while (current in merges && current !in visited) {
            visited.add(current)
            current = merges[current]!!
        }
        return current
    }
}
