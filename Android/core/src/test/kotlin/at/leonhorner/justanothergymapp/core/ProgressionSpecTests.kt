package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightMath
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.core.progression.ProgressionAction
import at.leonhorner.justanothergymapp.core.progression.ProgressionEngine
import at.leonhorner.justanothergymapp.core.progression.ProgressionOptions
import at.leonhorner.justanothergymapp.core.progression.SetTarget
import at.leonhorner.justanothergymapp.core.progression.TrainingBreak
import java.io.File
import java.util.UUID
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNotNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

@Serializable
private data class ProgressionCasesDocument(
    val formatVersion: Int,
    val cases: List<CaseSpec>,
) {
    @Serializable
    data class VariantSpec(
        val weightKind: WeightKind,
        val weightStep: Double? = null,
        val availableWeights: List<Double>? = null,
    )

    @Serializable
    data class RepRangeSpec(
        val min: Int,
        val max: Int,
    )

    @Serializable data class BreakSpec(val exerciseDays: Int, val muscleDays: Int)

    @Serializable data class OptionsSpec(val startsAtBestSet: Boolean)

    @Serializable data class SessionSpec(val sets: List<WorkoutSet>)

    @Serializable
    data class TargetSpec(val weight: Double, val reps: Int) {
        val target: SetTarget
            get() = SetTarget(weight, reps)
    }

    @Serializable
    data class ExpectedSpec(
        val action: ProgressionAction? = null,
        val workingWeight: Double? = null,
        val targetReps: List<Int>? = null,
        val targetWeights: List<Double>? = null,
        val nextSetWeight: Double? = null,
        val remainingSets: List<TargetSpec>? = null,
        val stagnation: Boolean? = null,
        val resetWeight: Double? = null,
        val resetReps: List<Int>? = null,
    )

    @Serializable
    data class CaseSpec(
        val id: String,
        val rule: Int,
        val description: String,
        val variant: VariantSpec,
        val repRange: RepRangeSpec,
        val plannedSets: Int,
        val trainingBreak: BreakSpec? = null,
        val options: OptionsSpec? = null,
        val history: List<SessionSpec>,
        val currentSession: SessionSpec? = null,
        val remainingSets: List<TargetSpec>? = null,
        val expected: ExpectedSpec,
    )
}

internal object RepoPaths {
    val root: File by lazy {
        var dir = File(System.getProperty("user.dir")).canonicalFile
        repeat(6) {
            if (File(dir, "spec/progression/cases.json").exists()) return@lazy dir
            dir = dir.parentFile ?: return@lazy dir
        }
        error("Could not locate repository root from ${System.getProperty("user.dir")}")
    }

    fun file(relative: String): File = File(root, relative)
}

class ProgressionSpecTests {
    private val json = Json { ignoreUnknownKeys = true }

    private fun loadDocument(): ProgressionCasesDocument {
        val raw = RepoPaths.file("spec/progression/cases.json").readText(Charsets.UTF_8)
        return json.decodeFromString(ProgressionCasesDocument.serializer(), raw)
    }

    @Test
    fun uniqueNonEmptyIdsAndAllRulesCovered() {
        val document = loadDocument()
        assertFalse(document.cases.isEmpty())
        val ids = document.cases.map { it.id }
        assertEquals(ids.size, ids.toSet().size, "Case IDs must be unique")
        for (c in document.cases) {
            assertTrue(c.id.isNotBlank(), "Case id must not be blank")
            assertTrue(c.description.isNotBlank(), "Case description must not be blank for ${c.id}")
        }
        val coveredRules = document.cases.map { it.rule }.toSet()
        for (rule in 1..9) {
            assertTrue(rule in coveredRules, "Rule $rule must have at least one normative case")
        }
    }

    @Test
    fun allNormativeCasesMatchProgressionEngine() {
        val document = loadDocument()
        assertFalse(document.cases.isEmpty())

        for (testCase in document.cases) {
            val variant =
                Variant(
                    exerciseId = UUID.randomUUID(),
                    equipment = "Test",
                    weightKind = testCase.variant.weightKind,
                    weightStep = testCase.variant.weightStep,
                    availableWeights = testCase.variant.availableWeights,
                )
            val repRange = RepRange(min = testCase.repRange.min, max = testCase.repRange.max)

            val currentSession = testCase.currentSession
            val expectedNextWeight = testCase.expected.nextSetWeight
            if (currentSession != null && expectedNextWeight != null) {
                val actualNextWeight =
                    ProgressionEngine.suggestNextSetWeight(
                        variant = variant,
                        repRange = repRange,
                        currentSessionSets = currentSession.sets,
                    )
                assertNotNull(
                    actualNextWeight,
                    "Case '${testCase.id}' expected nextSetWeight $expectedNextWeight",
                )
                assertTrue(
                    WeightMath.areEqual(actualNextWeight!!, expectedNextWeight),
                    "Case '${testCase.id}' failed: expected nextSetWeight $expectedNextWeight, got $actualNextWeight",
                )
                testCase.remainingSets?.let { remainingSets ->
                    assertEquals(
                        testCase.expected.remainingSets?.map { it.target },
                        ProgressionEngine.suggestRemainingSets(
                            variant = variant,
                            repRange = repRange,
                            currentSessionSets = currentSession.sets,
                            plannedSets = remainingSets.map { it.target },
                        ),
                        "Case '${testCase.id}' remainingSets mismatch",
                    )
                }
                continue
            }

            val suggestion =
                ProgressionEngine.suggestNextSession(
                    variant = variant,
                    repRange = repRange,
                    plannedSets = testCase.plannedSets,
                    history = testCase.history.map { it.sets },
                    trainingBreak =
                        testCase.trainingBreak?.let {
                            TrainingBreak(it.exerciseDays, it.muscleDays)
                        },
                    options =
                        testCase.options?.let { ProgressionOptions(it.startsAtBestSet) }
                            ?: ProgressionOptions(),
                )

            testCase.expected.action?.let { expected ->
                assertEquals(expected, suggestion.action, "Case '${testCase.id}' action mismatch")
            }
            testCase.expected.workingWeight?.let { expected ->
                assertNotNull(
                    suggestion.workingWeight,
                    "Case '${testCase.id}' expected workingWeight $expected",
                )
                assertTrue(
                    WeightMath.areEqual(suggestion.workingWeight!!, expected),
                    "Case '${testCase.id}' expected workingWeight $expected, got ${suggestion.workingWeight}",
                )
            }
            // Without target weights in the case, every set uses the working weight.
            assertEquals(
                testCase.expected.targetWeights,
                suggestion.targetWeights,
                "Case '${testCase.id}' targetWeights mismatch",
            )
            testCase.expected.targetReps?.let { expected ->
                assertEquals(
                    expected,
                    suggestion.targetReps,
                    "Case '${testCase.id}' targetReps mismatch",
                )
            }
            testCase.expected.stagnation?.let { expected ->
                assertEquals(
                    expected,
                    suggestion.isStagnating,
                    "Case '${testCase.id}' stagnation mismatch",
                )
            }
            // Stagnating cases and breaks always state the reset; null means that none is
            // suggested.
            if (testCase.expected.stagnation == true || testCase.trainingBreak != null) {
                assertEquals(
                    testCase.expected.resetWeight,
                    suggestion.resetWeight,
                    "Case '${testCase.id}' resetWeight mismatch",
                )
                assertEquals(
                    testCase.expected.resetReps,
                    suggestion.resetReps,
                    "Case '${testCase.id}' resetReps mismatch",
                )
            }
        }
    }
}
