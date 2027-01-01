package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.EditNote
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.VariantResolver
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.weightUnitForGym
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.GymStoreState
import at.leonhorner.justanothergymapp.training.ActiveExerciseItem
import at.leonhorner.justanothergymapp.training.ActiveWorkoutController
import at.leonhorner.justanothergymapp.training.ActiveWorkoutState
import at.leonhorner.justanothergymapp.ui.components.GymListRow
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.exercises.rememberMainImages
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens
import java.util.UUID

/** One exercise of the running workout: header, sets and note. */
@Composable
fun ExercisePage(
    pageIdx: Int,
    item: ActiveExerciseItem,
    controller: ActiveWorkoutController,
    workout: ActiveWorkoutState,
    store: GymStore,
    storeState: GymStoreState,
    dialogs: ActiveWorkoutDialogState,
    darkTheme: Boolean,
    onCheckOff: (exerciseIndex: Int, setIndex: Int) -> Unit,
    onChooseVariant: (exerciseIndex: Int, variantId: UUID) -> Unit,
) {
    val weightUnit = storeState.snapshot.weightUnitForGym(workout.gymId)
    val gym = storeState.snapshot.gyms.firstOrNull { it.id == workout.gymId }
    val exercise = storeState.snapshot.exercises.firstOrNull { it.id == item.exerciseId }
    val variant =
        item.variantId?.let { vid ->
            storeState.snapshot.variants.firstOrNull { it.id == vid }
        }
    val matchingVariants =
        VariantResolver.matchingVariants(
            item.exerciseId,
            workout.gymId,
            storeState.snapshot.variants,
        )
    val adoptableVariants =
        workout.gymId
            ?.let { gymId ->
                VariantResolver.adoptableVariants(
                    item.exerciseId,
                    gymId,
                    storeState.snapshot.variants,
                )
            }
            .orEmpty()
    // The variant in use can belong to another gym only.
    val otherGymVariants = adoptableVariants.filter { it.id != item.variantId }

    val mainImages = rememberMainImages(store)

    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        item {
            ExerciseHeaderCard(
                exerciseName = exercise?.name ?: "—",
                item = item,
                variant = variant,
                gym = gym,
                weightUnit = weightUnit,
                suggestsWeights = storeState.suggestsWeights,
                darkTheme = darkTheme,
                onOpenDetails = { dialogs.detailExerciseIndex = pageIdx },
                onLinkSuperset = { dialogs.supersetIndex = pageIdx },
                onToggleSkip = { controller.toggleSkipExercise(pageIdx) },
                onSubstitute = { dialogs.substitutingIndex = pageIdx },
                onRemove = { controller.removeExercise(pageIdx) },
                onEditTarget = { dialogs.targetEditingIndex = pageIdx },
                onEditSettings = { dialogs.settingsVariantId = it },
                onChoosePlateSet = { dialogs.plateSetVariantId = it },
                onApplyReset = { controller.applyManualStagnationReset(pageIdx, store) },
                onKeepWeight = { controller.dismissStagnation(pageIdx) },
                variantChooser = {
                    VariantChooser(
                        variant = variant,
                        hasGym = workout.gymId != null,
                        gymName = gym?.name,
                        gyms = storeState.snapshot.gyms,
                        matchingVariants = matchingVariants,
                        otherGymVariants = otherGymVariants,
                        mediaStorage = store.mediaStorage,
                        mainImages = mainImages,
                        onChoose = { onChooseVariant(pageIdx, it.id) },
                        onCreate = {
                            dialogs.createVariantForExercise = pageIdx to item.exerciseId
                        },
                    )
                },
            )
        }

        if (variant == null) {
            item {
                MissingVariantCard(
                    snapshot = storeState.snapshot,
                    hasGym = workout.gymId != null,
                    // Without a gym every variant matches, for example after the chosen one was
                    // deleted.
                    choices = matchingVariants + adoptableVariants,
                    mediaStorage = store.mediaStorage,
                    mainImages = mainImages,
                    onChoose = { onChooseVariant(pageIdx, it.id) },
                    onCreate = { dialogs.createVariantForExercise = pageIdx to item.exerciseId },
                )
            }
        }

        // Tabular set list
        if (variant != null || item.sets.any { it.isCompleted })
            item {
                GymSectionCard {
                    SetTable(
                        item = item,
                        weightKind = variant?.weightKind ?: WeightKind.absolute,
                        weightUnit = weightUnit,
                        column = storeState.workoutColumn,
                        completedForeground =
                            if (darkTheme) GymThemeTokens.CompletedTextDark
                            else GymThemeTokens.CompletedTextLight,
                        canCheckOff = { controller.isSetCheckOffEnabled(pageIdx, it) },
                        onCheckOff = { onCheckOff(pageIdx, it) },
                        onEditValues = { dialogs.editingSetTarget = pageIdx to it },
                        onAddWarmUp = { controller.addWarmUpSet(pageIdx, store) },
                        onAddSet = { controller.addWorkingSet(pageIdx, store) },
                        onRemoveSet = { controller.deleteLastOpenWorkingSet(pageIdx, store) },
                        onEditRest = { dialogs.restEditingIndex = pageIdx },
                    )
                }
            }

        item {
            GymSectionCard(contentPadding = PaddingValues(0.dp)) {
                GymListRow(
                    title = stringResource(R.string.workout_note_button),
                    subtitle = item.note,
                    onClick = {
                        dialogs.noteDraft = item.note
                        dialogs.noteEditingIndex = pageIdx
                    },
                    leading = {
                        Icon(
                            Icons.Filled.EditNote,
                            contentDescription = null,
                            tint = MaterialTheme.colorScheme.primary,
                        )
                    },
                )
            }
        }
    }
}
