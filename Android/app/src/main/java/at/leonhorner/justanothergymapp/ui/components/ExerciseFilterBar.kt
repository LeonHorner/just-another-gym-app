package at.leonhorner.justanothergymapp.ui.components

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.SearchOff
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.search.ExerciseFilter
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.EquipmentCatalog
import at.leonhorner.justanothergymapp.data.MuscleCatalog

/**
 * Filters for muscle, equipment and gym above a list of exercises. When an exercise is being
 * [substituted], a switch between its muscles and all exercises comes first.
 *
 * @param gym The gym to offer as a filter, or `null` without one.
 */
@Composable
fun ExerciseFilterBar(
    filter: ExerciseFilter,
    onFilterChange: (ExerciseFilter) -> Unit,
    snapshot: GymDataSnapshot,
    gym: Gym?,
    modifier: Modifier = Modifier,
    substituted: Exercise? = null,
) {
    val isGerman = AppFormatting.isGermanLocale()
    val sameMuscles = substituted?.primaryMuscles.orEmpty().toSet()
    val showsSameMuscles = sameMuscles.isNotEmpty() && filter.muscles == sameMuscles

    LaunchedEffect(gym?.id) {
        if (filter.gymId != null && filter.gymId != gym?.id) {
            onFilterChange(filter.copy(gymId = gym?.id))
        }
    }

    Column(modifier = modifier.fillMaxWidth()) {
        if (sameMuscles.isNotEmpty()) {
            ScopeSwitch(
                muscles = sameMuscles.joinToString { AppFormatting.localizedMuscle(it, isGerman) },
                showsSameMuscles = showsSameMuscles,
                onSelect = { onlySame ->
                    onFilterChange(filter.copy(muscles = if (onlySame) sameMuscles else emptySet()))
                },
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp),
            )
        }
        Row(
            modifier =
                Modifier.fillMaxWidth()
                    .horizontalScroll(rememberScrollState())
                    .padding(horizontal = 16.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            if (!showsSameMuscles) {
                FilterMenu(
                    title = stringResource(R.string.filter_muscle),
                    allTitle = stringResource(R.string.filter_all_muscles),
                    options =
                        MuscleCatalog.filterOptions(
                            snapshot.exercises.flatMap { it.primaryMuscles }
                        ),
                    selection = filter.muscles,
                    onSelectionChange = { onFilterChange(filter.copy(muscles = it)) },
                    localized = { AppFormatting.localizedMuscle(it, isGerman) },
                )
            }
            FilterMenu(
                title = stringResource(R.string.filter_equipment),
                allTitle = stringResource(R.string.filter_all_equipment),
                options = EquipmentCatalog.filterOptions(snapshot.variants.map { it.equipment }),
                selection = filter.equipment,
                onSelectionChange = { onFilterChange(filter.copy(equipment = it)) },
                localized = { AppFormatting.localizedEquipment(it, isGerman) },
            )
            if (gym != null) {
                val isOn = filter.gymId != null
                GymFilterChip(
                    selected = isOn,
                    onClick = { onFilterChange(filter.copy(gymId = if (isOn) null else gym.id)) },
                    label = { Text(stringResource(R.string.filter_in_gym, gym.name)) },
                    leadingIcon = if (isOn) ({ CheckIcon() }) else null,
                )
            }
        }
    }
}

@Composable
private fun ScopeSwitch(
    muscles: String,
    showsSameMuscles: Boolean,
    onSelect: (onlySameMuscles: Boolean) -> Unit,
    modifier: Modifier = Modifier,
) {
    @Composable
    fun option(title: String, isSelected: Boolean, onClick: () -> Unit, modifier: Modifier) {
        val shape = RoundedCornerShape(12.dp)
        Surface(
            shape = shape,
            color = if (isSelected) MaterialTheme.colorScheme.surface else Color.Transparent,
            contentColor = MaterialTheme.colorScheme.onSurface,
            shadowElevation = if (isSelected) 2.dp else 0.dp,
            modifier =
                modifier
                    .fillMaxHeight()
                    .clip(shape)
                    .selectable(isSelected, role = Role.RadioButton, onClick = onClick),
        ) {
            Box(
                modifier =
                    Modifier.heightIn(min = 48.dp).padding(horizontal = 8.dp, vertical = 4.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    title,
                    style = MaterialTheme.typography.labelLarge,
                    fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Normal,
                    textAlign = TextAlign.Center,
                )
            }
        }
    }

    Surface(
        shape = RoundedCornerShape(14.dp),
        color = MaterialTheme.colorScheme.surfaceVariant,
        modifier = modifier.fillMaxWidth(),
    ) {
        Row(Modifier.padding(2.dp).height(IntrinsicSize.Min).selectableGroup()) {
            option(
                stringResource(R.string.filter_same_muscle, muscles),
                showsSameMuscles,
                { onSelect(true) },
                Modifier.weight(1f),
            )
            option(
                stringResource(R.string.filter_all_exercises),
                !showsSameMuscles,
                { onSelect(false) },
                Modifier.weight(1f),
            )
        }
    }
}

/** Menu that stays open while several values are ticked. */
@Composable
private fun FilterMenu(
    title: String,
    allTitle: String,
    options: List<String>,
    selection: Set<String>,
    onSelectionChange: (Set<String>) -> Unit,
    localized: (String) -> String,
) {
    var isOpen by remember { mutableStateOf(false) }
    val selectedNames = options.filter { it in selection }.map(localized)
    val spoken = "$title: ${selectedNames.joinToString().ifEmpty { allTitle }}"

    Box {
        GymFilterChip(
            selected = selection.isNotEmpty(),
            onClick = { isOpen = true },
            label = {
                Text(
                    AppFormatting.filterTitle(selectedNames, title),
                    modifier = Modifier.semantics { contentDescription = spoken },
                )
            },
            trailingIcon = { Icon(Icons.Filled.ArrowDropDown, contentDescription = null) },
        )
        DropdownMenu(
            expanded = isOpen,
            onDismissRequest = { isOpen = false },
            modifier = Modifier.heightIn(max = 420.dp),
        ) {
            FilterMenuItem(allTitle, selection.isEmpty()) { onSelectionChange(emptySet()) }
            options.forEach { option ->
                val isSelected = option in selection
                FilterMenuItem(localized(option), isSelected) {
                    onSelectionChange(if (isSelected) selection - option else selection + option)
                }
            }
            HorizontalDivider()
            DropdownMenuItem(
                text = {
                    Text(
                        stringResource(R.string.common_done),
                        color = MaterialTheme.colorScheme.primary,
                    )
                },
                onClick = { isOpen = false },
            )
        }
    }
}

@Composable
private fun FilterMenuItem(title: String, isSelected: Boolean, onClick: () -> Unit) {
    DropdownMenuItem(
        text = { Text(title) },
        trailingIcon = if (isSelected) ({ CheckIcon() }) else null,
        modifier = Modifier.semantics { selected = isSelected },
        onClick = onClick,
    )
}

@Composable
private fun CheckIcon() {
    Icon(
        Icons.Filled.Check,
        contentDescription = null,
        tint = MaterialTheme.colorScheme.primary,
        modifier = Modifier.size(20.dp),
    )
}

/** Number of exercises found and, while filters are active, the button that removes them. */
@Composable
fun ExerciseResultHeader(
    count: Int,
    filter: ExerciseFilter,
    onClear: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier = modifier.fillMaxWidth().heightIn(min = 48.dp).padding(start = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            pluralStringResource(R.plurals.exercise_count, count, count),
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.weight(1f),
        )
        if (filter.isActive) {
            TextButton(onClick = onClear) { Text(stringResource(R.string.filter_clear)) }
        }
    }
}

/** Says that the filters hide every exercise and offers to remove them. */
@Composable
fun NoFilteredExerciseCard(onClear: () -> Unit) {
    GymEmptyStateCard(
        icon = Icons.Filled.SearchOff,
        title = stringResource(R.string.filter_no_matches_title),
        subtitle = stringResource(R.string.filter_no_matches_subtitle),
        actionLabel = stringResource(R.string.filter_clear),
        onAction = onClear,
    )
}
