package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlanCycle
import at.leonhorner.justanothergymapp.core.model.PlanCycleStatus
import at.leonhorner.justanothergymapp.core.model.PlanDayRestart
import at.leonhorner.justanothergymapp.core.model.PlanDayState
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.SkippedTrainingDay
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import java.time.Duration
import java.time.Instant
import java.util.UUID
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class PlanCycleTests {
    private val start = Instant.parse("2027-01-15T08:00:00Z")
    private val push = TrainingDay(name = "Push")
    private val legs = TrainingDay(name = "Legs")
    private val pull = TrainingDay(name = "Pull")
    private val version = PlanVersion(createdAt = start, days = listOf(push, legs, pull))

    private sealed interface Step {
        data class Train(val day: TrainingDay) : Step

        data class Skip(val day: TrainingDay) : Step

        data object Free : Step
    }

    private fun date(day: Int): Instant = start.plus(Duration.ofDays(day.toLong()))

    /** Runs one step per day, beginning the day after the plan was created. */
    private fun run(
        vararg steps: Step,
        plan: Plan = Plan(name = "PPL", versions = listOf(version)),
    ): Pair<Plan, List<WorkoutSession>> {
        val sessions = mutableListOf<WorkoutSession>()
        val skips = mutableListOf<SkippedTrainingDay>()
        steps.forEachIndexed { index, step ->
            val date = date(index + 1)
            when (step) {
                is Step.Train ->
                    sessions +=
                        WorkoutSession(
                            planVersionId = plan.versions.first().id,
                            trainingDayId = step.day.id,
                            startedAt = date,
                        )
                is Step.Skip ->
                    skips += SkippedTrainingDay(trainingDayId = step.day.id, skippedAt = date)
                Step.Free -> sessions += WorkoutSession(startedAt = date)
            }
        }
        return plan.copy(skippedDays = skips) to sessions
    }

    private fun status(vararg steps: Step): PlanCycleStatus {
        val (plan, sessions) = run(*steps)
        return PlanCycle.status(plan, sessions)!!
    }

    @Test
    fun newPlanStartsInCycleOneWithItsFirstDay() {
        val status = status()
        assertEquals(1, status.number)
        assertEquals(0, status.completedCycleCount)
        assertEquals(0, status.finishedDayCount)
        assertEquals(3, status.totalDayCount)
        assertEquals(push, status.nextDay)
        assertNull(status.undoableSkip)
    }

    @Test
    fun trainingAdvancesAndIgnoresFreeWorkouts() {
        val status = status(Step.Train(push), Step.Free)
        assertEquals(legs, status.nextDay)
        assertEquals(setOf(push.id), status.trainedDayIds)
        assertEquals(1, status.number)
    }

    @Test
    fun trainingEveryDayStartsTheNextCycle() {
        val status = status(Step.Train(push), Step.Train(legs), Step.Train(pull), Step.Train(push))
        assertEquals(2, status.number)
        assertEquals(setOf(push.id), status.trainedDayIds)
        assertEquals(legs, status.nextDay)
    }

    @Test
    fun dayLeftOpenByTrainingOutOfOrderCompletesTheCycleLater() {
        val open = status(Step.Train(push), Step.Train(pull))
        assertEquals(1, open.number)
        assertEquals(legs, open.nextDay)

        val completed = status(Step.Train(push), Step.Train(pull), Step.Train(legs))
        assertEquals(2, completed.number)
        assertEquals(pull, completed.nextDay)
    }

    @Test
    fun repeatedDayDoesNotAdvanceTheCycle() {
        val status = status(Step.Train(push), Step.Train(push))
        assertEquals(1, status.number)
        assertEquals(1, status.finishedDayCount)
        assertEquals(legs, status.nextDay)
    }

    @Test
    fun skippingAdvancesAndCompletesACycle() {
        val skipped = status(Step.Train(push), Step.Skip(legs))
        assertEquals(pull, skipped.nextDay)
        assertEquals(setOf(push.id), skipped.trainedDayIds)
        assertEquals(setOf(legs.id), skipped.skippedDayIds)
        assertEquals(legs.id, skipped.undoableSkip?.trainingDayId)

        val completed = status(Step.Train(push), Step.Skip(legs), Step.Train(pull))
        assertEquals(2, completed.number)
        assertEquals(push, completed.nextDay)
        assertNull(completed.undoableSkip)
    }

    @Test
    fun undoingASkipRestoresTheStateBeforeIt() {
        val (plan, sessions) = run(Step.Train(push), Step.Train(legs), Step.Skip(pull))
        val skipped = PlanCycle.status(plan, sessions)!!
        assertEquals(2, skipped.number)

        val undone =
            PlanCycle.status(
                plan.copy(skippedDays = plan.skippedDays - skipped.undoableSkip!!),
                sessions,
            )!!
        assertEquals(1, undone.number)
        assertEquals(pull, undone.nextDay)
    }

    @Test
    fun trainingASkippedDayReplacesTheSkip() {
        val status = status(Step.Skip(push), Step.Train(push))
        assertEquals(setOf(push.id), status.trainedDayIds)
        assertTrue(status.skippedDayIds.isEmpty())
        assertNull(status.undoableSkip)
        assertEquals(legs, status.nextDay)
    }

    @Test
    fun trainingTheDayWhoseSkipCompletedTheCycleDoesNotCountForTheNextOne() {
        val status = status(Step.Train(push), Step.Train(legs), Step.Skip(pull), Step.Train(pull))
        assertEquals(2, status.number)
        assertEquals(0, status.finishedDayCount)
        assertEquals(push, status.nextDay)
        assertNull(status.undoableSkip)
    }

    @Test
    fun everySessionAfterASkipCountsWithASingleTrainingDay() {
        val single =
            Plan(
                name = "Full body",
                versions = listOf(PlanVersion(createdAt = start, days = listOf(push))),
            )
        val (plan, sessions) = run(Step.Skip(push), Step.Train(push), plan = single)
        assertEquals(3, PlanCycle.status(plan, sessions)?.number)
    }

    @Test
    fun everyDayHasAStateInTheCurrentCycle() {
        val status = status(Step.Train(push), Step.Skip(legs))
        assertEquals(PlanDayState.TRAINED, status.dayState(push.id))
        assertEquals(PlanDayState.SKIPPED, status.dayState(legs.id))
        assertEquals(PlanDayState.NEXT, status.dayState(pull.id))
        assertEquals(PlanDayState.OPEN, status().dayState(pull.id))
    }

    @Test
    fun theDayOfTheRunningWorkoutIsRunningWhateverItsStateInTheCycle() {
        val status = status(Step.Train(push), Step.Skip(legs))
        listOf(push, legs, pull).forEach { day ->
            assertEquals(PlanDayState.RUNNING, status.dayState(day.id, runningDayId = day.id))
        }
        assertEquals(PlanDayState.NEXT, status.dayState(pull.id, runningDayId = push.id))
    }

    @Test
    fun startingAnOpenDayNeedsNoNotice() {
        val status = status(Step.Train(push))
        assertNull(status.restart(legs.id))
        assertNull(status.restart(pull.id))
    }

    @Test
    fun startingATrainedDayAgainDoesNotAdvanceTheCycle() {
        assertEquals(PlanDayRestart.ALREADY_TRAINED, status(Step.Train(push)).restart(push.id))
        assertEquals(
            PlanDayRestart.ALREADY_TRAINED,
            status(Step.Skip(push), Step.Train(push)).restart(push.id),
        )
    }

    @Test
    fun startingASkippedDayMakesItUp() {
        assertEquals(
            PlanDayRestart.MAKES_UP_SKIP,
            status(Step.Train(push), Step.Skip(legs)).restart(legs.id),
        )
    }

    @Test
    fun theDayWhoseSkipCompletedTheCycleCanBeMadeUpUntilTheNextWorkout() {
        val completed = status(Step.Train(push), Step.Train(legs), Step.Skip(pull))
        assertEquals(PlanDayRestart.MAKES_UP_SKIP, completed.restart(pull.id))
        assertEquals(PlanDayState.OPEN, completed.dayState(pull.id))
        assertNull(completed.restart(push.id))

        val continued =
            status(Step.Train(push), Step.Train(legs), Step.Skip(pull), Step.Train(push))
        assertNull(continued.restart(pull.id))
    }

    @Test
    fun aNewCycleHasNoFinishedDays() {
        val status = status(Step.Train(push), Step.Train(legs), Step.Train(pull))
        assertNull(status.restart(push.id))
        assertNull(status.restart(pull.id))
    }

    @Test
    fun aSingleTrainingDayIsNeverMadeUp() {
        val single =
            Plan(
                name = "Full body",
                versions = listOf(PlanVersion(createdAt = start, days = listOf(push))),
            )
        val (plan, sessions) = run(Step.Skip(push), plan = single)
        assertNull(PlanCycle.status(plan, sessions)!!.restart(push.id))
    }

    @Test
    fun editingAPlanKeepsTheCycle() {
        val (plan, sessions) = run(Step.Train(push), Step.Train(legs))
        val arms = TrainingDay(name = "Arms")
        val longer =
            plan.copy(
                versions =
                    plan.versions +
                        PlanVersion(createdAt = date(10), days = listOf(push, legs, pull, arms))
            )
        val extended = PlanCycle.status(longer, sessions)!!
        assertEquals(1, extended.number)
        assertEquals(pull, extended.nextDay)
        assertEquals(4, extended.totalDayCount)

        val shorter =
            longer.copy(
                versions =
                    longer.versions + PlanVersion(createdAt = date(11), days = listOf(push, legs))
            )
        val shortened = PlanCycle.status(shorter, sessions)!!
        assertEquals(2, shortened.number)
        assertEquals(push, shortened.nextDay)
    }

    @Test
    fun planWithoutADurationNeverCompletes() {
        val (plan, sessions) = run(Step.Train(push), Step.Train(legs), Step.Train(pull))
        val status = PlanCycle.status(plan, sessions)!!
        assertNull(status.durationCycles)
        assertFalse(status.isDurationCompleted)
    }

    @Test
    fun durationCompletesWithTheLastDayOfTheLastPlannedCycle() {
        val plan = Plan(name = "PPL", versions = listOf(version), durationCycles = 1)
        val (openPlan, openSessions) = run(Step.Train(push), Step.Train(legs), plan = plan)
        val open = PlanCycle.status(openPlan, openSessions)!!
        assertEquals(1, open.durationCycles)
        assertFalse(open.isDurationCompleted)

        val (donePlan, doneSessions) =
            run(Step.Train(push), Step.Train(legs), Step.Skip(pull), plan = plan)
        val done = PlanCycle.status(donePlan, doneSessions)!!
        assertTrue(done.isDurationCompleted)
        assertEquals(push, done.nextDay)
        assertFalse(
            PlanCycle.status(donePlan.copy(durationCycles = 2), doneSessions)!!.isDurationCompleted
        )
    }

    @Test
    fun aDurationBelowOneCycleCountsAsNoDuration() {
        val plan = Plan(name = "PPL", versions = listOf(version), durationCycles = 0)
        assertNull(PlanCycle.status(plan, emptyList())!!.durationCycles)
    }

    @Test
    fun durationIsOptionalInBackups() {
        val plan = Plan(name = "PPL", versions = listOf(version), durationCycles = 8)
        assertEquals(plan, Json.decodeFromString<Plan>(Json.encodeToString(plan)))
        val legacy = """{"id":"${UUID.randomUUID()}","name":"Old","versions":[]}"""
        assertNull(Json.decodeFromString<Plan>(legacy).durationCycles)
    }

    @Test
    fun planWithoutTrainingDaysHasNoCycle() {
        assertNull(PlanCycle.status(Plan(name = "Empty"), emptyList()))
    }

    @Test
    fun skippedDaysAreOptionalInBackups() {
        val (plan, _) = run(Step.Skip(push))
        assertEquals(plan, Json.decodeFromString<Plan>(Json.encodeToString(plan)))
        val legacy = """{"id":"${UUID.randomUUID()}","name":"Old","versions":[]}"""
        assertTrue(Json.decodeFromString<Plan>(legacy).skippedDays.isEmpty())
    }
}
