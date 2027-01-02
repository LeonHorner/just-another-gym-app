@file:UseSerializers(UuidSerializer::class)

package at.leonhorner.justanothergymapp.core.model

import java.util.UUID
import kotlinx.serialization.Serializable
import kotlinx.serialization.UseSerializers
import kotlinx.serialization.json.Json

/** Text available in both app languages. */
@Serializable
data class LocalizedCopy(val en: String, val de: String) {
    fun text(german: Boolean): String = if (german) de else en
}

/** How to set up and perform one variant. A text the user did not provide is empty. */
data class ExerciseInstructions(val setup: LocalizedCopy, val execution: LocalizedCopy) {
    companion object {
        /**
         * The own text to store for an edited [text]: `null` if it is empty or still the [standard]
         * text, so that the variant keeps following the standard text in every language.
         */
        fun ownText(text: String?, standard: LocalizedCopy?): String? =
            text?.trim()?.takeIf { it.isNotEmpty() && it != standard?.en && it != standard?.de }

        /**
         * The steps of a setup or execution [text]: its lines, or its sentences if it is one
         * paragraph. Markers such as "1." or "-" are left out, because the steps are numbered when
         * shown.
         */
        fun steps(text: String): List<String> {
            val trimmed = text.trim()
            if ('\n' !in trimmed) return sentences(trimmed)
            return trimmed
                .lines()
                .map { it.trim().replace(LIST_MARKER, "") }
                .filter { it.isNotEmpty() }
        }

        private val LIST_MARKER = Regex("""^(\d+[.)]|[-•*])\s+""")

        /**
         * Splits before a capital letter. A single letter before the period is an abbreviation such
         * as "z. B.".
         */
        private fun sentences(text: String): List<String> {
            val sentences = mutableListOf<MutableList<String>>()
            for (word in text.split(Regex("""\s+""")).filter { it.isNotEmpty() }) {
                val previous = sentences.lastOrNull()?.last()
                val endsSentence =
                    previous == null ||
                        previous.last() in ".!?" &&
                            !(previous.length == 2 && previous.first().isLetter())
                if (previous == null || endsSentence && word.first().isUpperCase()) {
                    sentences += mutableListOf(word)
                } else {
                    sentences.last() += word
                }
            }
            return sentences.map { it.joinToString(" ") }
        }
    }
}

/**
 * Built-in exercises defined by `spec/standard-exercises.json`.
 *
 * They become normal user data once added. Their ids are fixed, so backups, updates and both
 * platforms recognize them. Instructions are looked up here and never stored with the user data.
 */
@Serializable
data class StandardExerciseCatalog(val exercises: List<Entry>) {
    @Serializable
    data class Entry(
        val id: UUID,
        val name: LocalizedCopy,
        /** Other common names, used to recognize the same exercise in existing data. */
        val aliases: List<String>,
        val primaryMuscles: List<String>,
        val secondaryMuscles: List<String>,
        val description: LocalizedCopy,
        val variants: List<VariantEntry>,
    ) {
        val allNames: List<String>
            get() = listOf(name.en, name.de) + aliases

        fun exercise(german: Boolean): Exercise =
            Exercise(
                id = id,
                name = name.text(german),
                primaryMuscles = primaryMuscles,
                secondaryMuscles = secondaryMuscles,
                description = description.text(german),
            )
    }

    @Serializable
    data class VariantEntry(
        val id: UUID,
        val equipment: String,
        val gymAvailability: GymAvailability,
        val weightKind: WeightKind,
        val weightStep: Double? = null,
        val setup: LocalizedCopy,
        val execution: LocalizedCopy,
    ) {
        fun variant(exerciseId: UUID): Variant =
            Variant(
                id = id,
                exerciseId = exerciseId,
                gymAvailability = gymAvailability,
                equipment = equipment,
                weightKind = weightKind,
                weightStep = weightStep,
            )
    }

    // MARK: - Adding

    /**
     * Entries to add to [snapshot]: never one that was offered before (the user may have deleted
     * it) and never one that already exists under its id, name or another common name.
     */
    fun missingEntries(snapshot: GymDataSnapshot, offeredIds: Set<UUID> = emptySet()): List<Entry> {
        val existingIds = snapshot.exercises.map { it.id }.toSet()
        val existingNames = snapshot.exercises.flatMap { nameKeys(it.name) }.toSet()
        return exercises.filter { entry ->
            entry.id !in offeredIds &&
                entry.id !in existingIds &&
                entry.allNames.none { nameKey(it) in existingNames }
        }
    }

    // MARK: - Language

    /**
     * [exercise] with its standard name and description in the given language. Text the user
     * changed stays.
     *
     * Name and description switch together: if one of them is already in the target language, the
     * other one can only differ because the user entered it.
     */
    fun localized(exercise: Exercise, german: Boolean): Exercise {
        val entry = exercises.firstOrNull { it.id == exercise.id } ?: return exercise
        val isInTargetLanguage =
            isWritten(exercise.name, entry.name, german) ||
                isWritten(exercise.description, entry.description, german)
        if (isInTargetLanguage) return exercise

        fun switched(text: String, copy: LocalizedCopy) =
            if (text == copy.text(!german)) copy.text(german) else text
        return exercise.copy(
            name = switched(exercise.name, entry.name),
            description = switched(exercise.description, entry.description),
        )
    }

    /**
     * False for text that is the same in both languages, because it says nothing about the
     * language.
     */
    private fun isWritten(text: String, copy: LocalizedCopy, german: Boolean): Boolean =
        copy.en != copy.de && text == copy.text(german)

    // MARK: - Instructions

    /** Instructions to show for [variant]: the user's own texts, completed by the standard ones. */
    fun instructions(
        variant: Variant,
        exerciseName: String,
        equipment: String,
    ): ExerciseInstructions? {
        val standard = standardInstructions(variant, exerciseName, equipment)
        val setup = ownCopy(variant.setup) ?: standard?.setup
        val execution = ownCopy(variant.execution) ?: standard?.execution
        if (setup == null && execution == null) return null
        val empty = LocalizedCopy(en = "", de = "")
        return ExerciseInstructions(setup ?: empty, execution ?: empty)
    }

    private fun ownCopy(text: String?): LocalizedCopy? =
        ExerciseInstructions.ownText(text, standard = null)?.let { LocalizedCopy(en = it, de = it) }

    /**
     * Standard texts for [variant], matched by id or, for the user's own exercises, by
     * [exerciseName]. [equipment] is the canonical English type; instructions for other equipment
     * are never returned.
     */
    fun standardInstructions(
        variant: Variant,
        exerciseName: String,
        equipment: String,
    ): ExerciseInstructions? {
        val keys = nameKeys(exerciseName)
        val entry =
            exercises.firstOrNull { entry -> entry.variants.any { it.id == variant.id } }
                ?: exercises.firstOrNull { it.id == variant.exerciseId }
                ?: exercises.firstOrNull { entry -> entry.allNames.any { nameKey(it) in keys } }
        return entry
            ?.variants
            ?.firstOrNull {
                it.equipment == equipment &&
                    (it.weightKind == WeightKind.assisted) ==
                        (variant.weightKind == WeightKind.assisted)
            }
            ?.let { ExerciseInstructions(it.setup, it.execution) }
    }

    // MARK: - Import

    /**
     * The part of [existing] that an import of [incoming] must keep.
     *
     * Standard exercises are present on every device before a backup is restored. Untouched ones
     * give way to the version in the backup and to an own exercise with the same name. Everything
     * the user changed, uses in a plan or session, or lists in [keepingVariantIds] stays.
     */
    fun importBase(
        existing: GymDataSnapshot,
        incoming: GymDataSnapshot,
        keepingVariantIds: Set<UUID> = emptySet(),
    ): GymDataSnapshot {
        val incomingExercises = incoming.exercises.associateBy { it.id }
        val incomingVariants = incoming.variants.associateBy { it.id }
        val supersededIds = supersededExerciseIds(existing, incoming, keepingVariantIds)

        return existing.copy(
            exercises =
                existing.exercises.filterNot { exercise ->
                    val replacement = incomingExercises[exercise.id]
                    exercise.id in supersededIds ||
                        (replacement != null &&
                            isUnchanged(exercise) &&
                            localized(replacement, german = false) !=
                                localized(exercise, german = false))
                },
            variants =
                existing.variants.filterNot { variant ->
                    val replacement = incomingVariants[variant.id]
                    variant.exerciseId in supersededIds ||
                        (replacement != null &&
                            replacement != variant &&
                            isUnchanged(variant) &&
                            variant.id !in keepingVariantIds)
                },
        )
    }

    private fun supersededExerciseIds(
        existing: GymDataSnapshot,
        incoming: GymDataSnapshot,
        keepingVariantIds: Set<UUID>,
    ): Set<UUID> {
        val existingById = existing.exercises.associateBy { it.id }
        val incomingIds = incoming.exercises.map { it.id }.toSet()
        val incomingNames = incoming.exercises.flatMap { nameKeys(it.name) }.toSet()
        val plannedIds =
            (existing.plans + incoming.plans)
                .flatMap { it.versions }
                .flatMap { it.days }
                .flatMap { it.exercises }
                .plus(
                    (existing.plannedWorkouts + incoming.plannedWorkouts).flatMap { it.exercises }
                )
                .map { it.exerciseId }
                .toSet()
        val loggedIds =
            (existing.sessions + incoming.sessions)
                .flatMap { it.exercises }
                .map { it.variantId }
                .toSet()

        return exercises
            .filter { entry ->
                val exercise = existingById[entry.id]
                exercise != null &&
                    isUnchanged(exercise) &&
                    entry.id !in incomingIds &&
                    entry.id !in plannedIds &&
                    entry.allNames.any { nameKey(it) in incomingNames } &&
                    existing.variants
                        .filter { it.exerciseId == entry.id }
                        .all {
                            isUnchanged(it) && it.id !in loggedIds && it.id !in keepingVariantIds
                        }
            }
            .map { it.id }
            .toSet()
    }

    private fun isUnchanged(exercise: Exercise): Boolean {
        val entry = exercises.firstOrNull { it.id == exercise.id } ?: return false
        return exercise == entry.exercise(german = false) ||
            exercise == entry.exercise(german = true)
    }

    private fun isUnchanged(variant: Variant): Boolean {
        val entry = exercises.firstOrNull { it.id == variant.exerciseId } ?: return false
        return entry.variants.firstOrNull { it.id == variant.id }?.variant(entry.id) == variant
    }

    companion object {
        private const val RESOURCE = "standard-exercises.json"
        private val json = Json { ignoreUnknownKeys = true }

        /** The catalog that ships with the app. */
        val bundled: StandardExerciseCatalog by lazy {
            val stream =
                checkNotNull(
                    StandardExerciseCatalog::class.java.classLoader?.getResourceAsStream(RESOURCE)
                ) {
                    "$RESOURCE is missing from the build"
                }
            json.decodeFromString(
                serializer(),
                stream.use { it.readBytes().toString(Charsets.UTF_8) },
            )
        }

        private fun nameKey(name: String): String = name.trim().lowercase()

        /** The full name and the name without a trailing addition such as "(Barbell)". */
        private fun nameKeys(name: String): List<String> {
            val key = nameKey(name)
            val open = key.lastIndexOf('(')
            if (!key.endsWith(")") || open <= 0) return listOf(key)
            return listOf(key, nameKey(key.substring(0, open)))
        }
    }
}
