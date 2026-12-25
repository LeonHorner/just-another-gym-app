package at.leonhorner.justanothergymapp.ui.components

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R

/**
 * Full-screen sheet with a title and a close button. The content receives the padding of the bars.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun GymFullScreenSheet(
    title: String,
    onDismiss: () -> Unit,
    /** Called by the system back gesture, for example to ask before changes are discarded. */
    onBack: () -> Unit = onDismiss,
    /** Closing then asks before the changes are discarded. */
    hasUnsavedChanges: Boolean = false,
    closeLabel: String = stringResource(R.string.common_close),
    showClose: Boolean = true,
    actions: @Composable RowScope.() -> Unit = {},
    bottomBar: @Composable () -> Unit = {},
    content: @Composable (PaddingValues) -> Unit,
) {
    var asksToDiscard by remember { mutableStateOf(false) }
    val close = { if (hasUnsavedChanges) asksToDiscard = true else onDismiss() }
    GymFullScreen(onBack = { if (hasUnsavedChanges) asksToDiscard = true else onBack() }) {
        Scaffold(
            modifier = Modifier.fillMaxSize().imePadding().dismissesKeyboard(),
            containerColor = MaterialTheme.colorScheme.background,
            topBar = {
                TopAppBar(
                    title = { Text(title, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                    navigationIcon = {
                        if (showClose) {
                            IconButton(onClick = close) {
                                Icon(Icons.Filled.Close, contentDescription = closeLabel)
                            }
                        }
                    },
                    actions = actions,
                    colors = gymTopBarColors(),
                )
            },
            bottomBar = bottomBar,
            content = content,
        )
    }
    if (asksToDiscard) {
        DiscardChangesDialog(
            onDiscard = {
                asksToDiscard = false
                onDismiss()
            },
            onKeep = { asksToDiscard = false },
        )
    }
}

@Composable
fun DiscardChangesDialog(onDiscard: () -> Unit, onKeep: () -> Unit) {
    GymConfirmDialog(
        title = stringResource(R.string.discard_title),
        message = stringResource(R.string.discard_message),
        confirmLabel = stringResource(R.string.discard_confirm),
        cancelLabel = stringResource(R.string.discard_keep),
        onConfirm = onDiscard,
        onDismiss = onKeep,
    )
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun gymTopBarColors() =
    TopAppBarDefaults.topAppBarColors(
        containerColor = MaterialTheme.colorScheme.background,
        scrolledContainerColor = MaterialTheme.colorScheme.background,
    )

/** Icon on a tinted rounded square that makes rows easy to tell apart. */
@Composable
fun GymIconBadge(
    icon: ImageVector,
    modifier: Modifier = Modifier,
    containerColor: Color = MaterialTheme.colorScheme.primaryContainer,
    contentColor: Color = MaterialTheme.colorScheme.primary,
    size: Dp = 36.dp,
) {
    Surface(
        shape = RoundedCornerShape(size * 0.3f),
        color = containerColor,
        modifier = modifier.size(size),
    ) {
        Box(contentAlignment = Alignment.Center) {
            Icon(
                icon,
                contentDescription = null,
                tint = contentColor,
                modifier = Modifier.size(size * 0.56f),
            )
        }
    }
}

/**
 * Row of a [GymSectionCard] without padding: the touch feedback fills the full width of the card.
 */
@Composable
fun GymListRow(
    title: String,
    modifier: Modifier = Modifier,
    subtitle: String? = null,
    titleColor: Color = MaterialTheme.colorScheme.onSurface,
    enabled: Boolean = true,
    onClick: (() -> Unit)? = null,
    leading: (@Composable () -> Unit)? = null,
    trailing: @Composable RowScope.() -> Unit = { if (onClick != null) GymChevron() },
) {
    Row(
        modifier =
            modifier
                .fillMaxWidth()
                .then(
                    if (onClick != null)
                        Modifier.clickable(enabled = enabled, role = Role.Button, onClick = onClick)
                    else Modifier
                )
                .heightIn(min = 56.dp)
                .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        leading?.invoke()
        Column(modifier = Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.bodyLarge, color = titleColor)
            if (!subtitle.isNullOrBlank()) {
                Text(
                    subtitle,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
        trailing()
    }
}

@Composable
fun GymChevron() {
    Icon(
        Icons.AutoMirrored.Filled.KeyboardArrowRight,
        contentDescription = null,
        tint = MaterialTheme.colorScheme.outline,
        modifier = Modifier.size(22.dp),
    )
}

/** Heading above a group of cards, with an optional action on the right. */
@Composable
fun GymSectionTitle(
    text: String,
    modifier: Modifier = Modifier,
    action: @Composable RowScope.() -> Unit = {},
) {
    Row(
        modifier = modifier.fillMaxWidth().padding(start = 4.dp, top = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = text,
            style = MaterialTheme.typography.titleMedium,
            modifier = Modifier.weight(1f).semantics { heading() },
        )
        action()
    }
}

@Composable
fun GymSearchField(value: String, onValueChange: (String) -> Unit, modifier: Modifier = Modifier) {
    TextField(
        value = value,
        onValueChange = onValueChange,
        leadingIcon = { Icon(Icons.Filled.Search, contentDescription = null) },
        trailingIcon =
            if (value.isEmpty()) {
                null
            } else {
                {
                    IconButton(onClick = { onValueChange("") }) {
                        Icon(
                            Icons.Filled.Close,
                            contentDescription = stringResource(R.string.common_clear_search),
                        )
                    }
                }
            },
        placeholder = { Text(stringResource(R.string.common_search)) },
        singleLine = true,
        shape = CircleShape,
        colors =
            TextFieldDefaults.colors(
                focusedContainerColor = MaterialTheme.colorScheme.surface,
                unfocusedContainerColor = MaterialTheme.colorScheme.surface,
                focusedIndicatorColor = Color.Transparent,
                unfocusedIndicatorColor = Color.Transparent,
            ),
        modifier = modifier.fillMaxWidth(),
    )
}
