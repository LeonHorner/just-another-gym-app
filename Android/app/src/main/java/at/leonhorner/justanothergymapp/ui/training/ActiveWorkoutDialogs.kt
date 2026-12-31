package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.text
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.BodyWeightLog
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.plateSetFor
import at.leonhorner.justanothergymapp.core.model.weightUnitForGym
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.GymStoreState
import at.leonhorner.justanothergymapp.training.ActiveWorkoutController
import at.leonhorner.justanothergymapp.training.ActiveWorkoutState
import at.leonhorner.justanothergymapp.ui.bodyweight.LocalTracksBodyWeight
import at.leonhorner.justanothergymapp.ui.components.ExercisePickerSheet
import at.leonhorner.justanothergymapp.ui.exercises.VariantEditorSheet
import java.util.UUID

/** Which dialogs and sheets of the running workout are open, and for which exercise or set. */
@Stable
class ActiveWorkoutDialogState {
    var showOverviewSheet by mutableStateOf(false)
    var substitutingIndex by mutableStateOf<Int?>(null)
    var showAddExerciseSheet by mutableStateOf(false)
    var showFinishSheet by mutableStateOf(false)
    var supersetIndex by mutableStateOf<Int?>(null)
    var detailExerciseIndex by mutableStateOf<Int?>(null)
    /** Exercise and set index. */
    var editingSetTarget by mutableStateOf<Pair<Int, Int>?>(null)
    var plateSetVariantId by mutableStateOf<UUID?>(null)
    var settingsVariantId by mutableStateOf<UUID?>(null)
    var noteEditingIndex by mutableStateOf<Int?>(null)
    var noteDraft by mutableStateOf("")
    var targetEditingIndex by mutableStateOf<Int?>(null)
    var restEditingIndex by mutableStateOf<Int?>(null)
    /** Exercise index and id of the exercise. */
    var createVariantForExercise by mutableStateOf<Pair<Int, UUID>?>(null)
    /** Exercise index and variant id waiting for the decision about the sets already logged. */
    var pendingVariantSwitch by mutableStateOf<Pair<Int, UUID>?>(null)
}

/** Everything that opens above the running workout. */
@Composable
fun ActiveWorkoutDialogs(
    dialogs: ActiveWorkoutDialogState,
    controller: ActiveWorkoutController,
    workout: ActiveWorkoutState,
    store: GymStore,
    storeState: GymStoreState,
    darkTheme: Boolean,
    onChooseVariant: (exerciseIndex: Int, variantId: UUID) -> Unit,
    onUseVariant: (exerciseIndex: Int, variantId: UUID, includesLoggedSets: Boolean) -> Unit,
    onFinish: () -> Unit,
    onDiscard: () -> Unit,
) {
    val weightUnit = storeState.snapshot.weightUnitForGym(workout.gymId)
    val gym = storeState.snapshot.gyms.firstOrNull { it.id == workout.gymId }
    val isGerman = AppFormatting.isGermanLocale()

    dialogs.editingSetTarget?.let { (exIdx, setIdx) ->
        val item = workout.exercises.getOrNull(exIdx)
        val row = item?.sets?.getOrNull(setIdx)
        if (item != null && row != null) {
            val variant =
                item.variantId?.let { vid ->
                    storeState.snapshot.variants.firstOrNull { it.id == vid }
                }
            val isNextUnlogged =
                !row.isCompleted && controller.nextUnloggedSetIndex(exIdx) == setIdx
            SetInputBottomSheet(
                row = row,
                repRange = item.repRange,
                variant = variant,
                plateSet = variant?.let { gym?.plateSetFor(it.id) },
                darkTheme = darkTheme,
                weightUnit = weightUnit,
                isNextUnlogged = isNextUnlogged,
                referenceWeight = controller.referenceWeight(exIdx, setIdx),
                bodyWeight =
                    BodyWeightLog.latest(storeState.snapshot.bodyWeights)?.weight.takeIf {
                        LocalTracksBodyWeight.current
                    },
                onSave = { w, r, rir, checkOff ->
                    controller.updateSet(
                        exIdx,
                        setIdx,
                        w,
                        r,
                        rir,
                        confirmCheckOff = checkOff,
                        store = store,
                    )
                },
                onDelete = { controller.deleteSet(exIdx, setIdx, store) },
                onDismiss = { dialogs.editingSetTarget = null },
            )
        }
    }

    dialogs.plateSetVariantId?.let { variantId ->
        if (gym != null) {
            PlateSetPickerSheet(
                store,
                gym,
                variantId,
                weightUnit,
                onDismiss = { dialogs.plateSetVariantId = null },
            )
        }
    }

    dialogs.settingsVariantId?.let { variantId ->
        val variant = storeState.snapshot.variants.firstOrNull { it.id == variantId }
        if (variant != null) {
            MachineSettingsDialog(
                variant = variant,
                exerciseName =
                    storeState.snapshot.exercises.firstOrNull { it.id == variant.exerciseId }?.name,
                isGerman = isGerman,
                onSave = { settings ->
                    store.saveSettings(variantId, settings)
                    dialogs.settingsVariantId = null
                },
                onDismiss = { dialogs.settingsVariantId = null },
            )
        }
    }

    dialogs.detailExerciseIndex?.let { idx ->
        val item = workout.exercises.getOrNull(idx)
        val ex = item?.let { itItem ->
            storeState.snapshot.exercises.firstOrNull { it.id == itItem.exerciseId }
        }
        val variant =
            item?.variantId?.let { vid ->
                storeState.snapshot.variants.firstOrNull { it.id == vid }
            }
        if (item != null && ex != null) {
            ActiveExerciseDetailSheet(
                ex,
                variant,
                item,
                weightUnit,
                store,
                onDismiss = { dialogs.detailExerciseIndex = null },
            )
        }
    }

    if (dialogs.showOverviewSheet) {
        DayOverviewSheet(
            controller = controller,
            store = store,
            onAddExercise = {
                dialogs.showOverviewSheet = false
                dialogs.showAddExerciseSheet = true
            },
            onFinish = {
                dialogs.showOverviewSheet = false
                dialogs.showFinishSheet = true
            },
            onDismiss = { dialogs.showOverviewSheet = false },
        )
    }

    dialogs.substitutingIndex?.let { idx ->
        fun substitute(exerciseId: UUID) {
            controller.substituteExercise(idx, exerciseId, store)
            dialogs.substitutingIndex = null
        }
        ExercisePickerSheet(
            snapshot = storeState.snapshot,
            gymId = workout.gymId,
            substituted =
                storeState.snapshot.exercises.firstOrNull {
                    it.id == workout.exercises.getOrNull(idx)?.exerciseId
                },
            onPick = { substitute(it.id) },
            onCreateNew = { name -> substitute(store.saveExercise(Exercise(name = name)).id) },
            onDismiss = { dialogs.substitutingIndex = null },
        )
    }

    if (dialogs.showAddExerciseSheet) {
        ExercisePickerSheet(
            snapshot = storeState.snapshot,
            gymId = workout.gymId,
            onPick = { exercise ->
                controller.addExerciseToSession(exercise.id, store)
                dialogs.showAddExerciseSheet = false
            },
            onCreateNew = { name ->
                controller.addExerciseToSession(store.saveExercise(Exercise(name = name)).id, store)
                dialogs.showAddExerciseSheet = false
            },
            onDismiss = { dialogs.showAddExerciseSheet = false },
        )
    }

    dialogs.supersetIndex?.let { idx ->
        LinkSupersetSheet(
            controller = controller,
            currentIndex = idx,
            store = store,
            onAddExercise = {
                dialogs.supersetIndex = null
                dialogs.showAddExerciseSheet = true
            },
            onDismiss = { dialogs.supersetIndex = null },
        )
    }

    dialogs.noteEditingIndex?.let { idx ->
        AlertDialog(
            onDismissRequest = { dialogs.noteEditingIndex = null },
            title = { Text(stringResource(R.string.workout_note_button)) },
            text = {
                OutlinedTextField(
                    value = dialogs.noteDraft,
                    onValueChange = { dialogs.noteDraft = it },
                    modifier = Modifier.fillMaxWidth(),
                    minLines = 2,
                )
            },
            confirmButton = {
                Button(
                    onClick = {
                        controller.updateNote(idx, dialogs.noteDraft)
                        dialogs.noteEditingIndex = null
                    }
                ) {
                    Text(stringResource(R.string.common_save))
                }
            },
            dismissButton = {
                TextButton(onClick = { dialogs.noteEditingIndex = null }) {
                    Text(stringResource(R.string.common_cancel))
                }
            },
        )
    }

    dialogs.targetEditingIndex?.let { idx ->
        workout.exercises.getOrNull(idx)?.let { item ->
            TargetDialog(
                item = item,
                onSave = { range, rest ->
                    controller.updateTarget(idx, range, rest, store)
                    dialogs.targetEditingIndex = null
                },
                onDismiss = { dialogs.targetEditingIndex = null },
            )
        }
    }

    dialogs.restEditingIndex?.let { idx ->
        workout.exercises.getOrNull(idx)?.let { item ->
            ExerciseRestDialog(
                exerciseName =
                    storeState.snapshot.exercises.firstOrNull { it.id == item.exerciseId }?.name
                        ?: "—",
                initialSeconds = item.restSeconds,
                onSave = { seconds ->
                    controller.updateRest(idx, seconds)
                    dialogs.restEditingIndex = null
                },
                onDismiss = { dialogs.restEditingIndex = null },
            )
        }
    }

    dialogs.createVariantForExercise?.let { (exIdx, exId) ->
        VariantEditorSheet(
            store = store,
            exerciseId = exId,
            existingVariant = null,
            defaultGymId = workout.gymId,
            onSaved = { saved -> onChooseVariant(exIdx, saved.id) },
            onDismiss = { dialogs.createVariantForExercise = null },
        )
    }

    dialogs.pendingVariantSwitch?.let { (exIdx, variantId) ->
        val currentVariantId = workout.exercises.getOrNull(exIdx)?.variantId
        SwitchVariantDialog(
            currentEquipment = storeState.variantLabel(currentVariantId, isGerman).orEmpty(),
            onSwitch = { includesLoggedSets ->
                dialogs.pendingVariantSwitch = null
                onUseVariant(exIdx, variantId, includesLoggedSets)
            },
            onDismiss = { dialogs.pendingVariantSwitch = null },
        )
    }

    if (workout.showsBreakNotice) {
        BreakNoticeSheet(controller = controller, store = store, snapshot = storeState.snapshot)
    }

    if (dialogs.showFinishSheet) {
        FinishWorkoutSheet(
            controller = controller,
            onSave = {
                dialogs.showFinishSheet = false
                onFinish()
            },
            onDiscard = {
                dialogs.showFinishSheet = false
                onDiscard()
            },
            onDismiss = { dialogs.showFinishSheet = false },
        )
    }
}
