package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material3.Button
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.data.MainImage
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.exercises.MainImageThumbnail
import at.leonhorner.justanothergymapp.ui.exercises.distinctVariantName
import java.util.UUID

/** Takes the place of the sets until it is clear which equipment they belong to. */
@Composable
fun MissingVariantCard(
    snapshot: GymDataSnapshot,
    hasGym: Boolean,
    choices: List<Variant>,
    mediaStorage: LocalMediaStorage,
    mainImages: Map<UUID, MainImage>,
    onChoose: (Variant) -> Unit,
    onCreate: () -> Unit,
) {
    GymSectionCard {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(
                stringResource(
                    if (hasGym) R.string.workout_missing_variant_gym_title
                    else R.string.workout_missing_variant_title
                ),
                style = MaterialTheme.typography.titleMedium,
            )
            Text(
                stringResource(R.string.workout_missing_variant_message),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            choices.forEach { variant ->
                FilledTonalButton(
                    onClick = { onChoose(variant) },
                    modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
                ) {
                    mainImages[variant.id]?.let {
                        MainImageThumbnail(mediaStorage, it, size = 40.dp)
                        Spacer(Modifier.width(10.dp))
                    }
                    Text(
                        stringResource(
                            R.string.workout_adopt_variant,
                            snapshot.distinctVariantName(variant, choices),
                        )
                    )
                }
            }
            Button(onClick = onCreate, modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)) {
                Icon(Icons.Filled.Add, contentDescription = null)
                Spacer(Modifier.width(6.dp))
                Text(stringResource(R.string.variants_add))
            }
        }
    }
}
