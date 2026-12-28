package at.leonhorner.justanothergymapp.ui.exercises

import android.content.Context
import android.content.pm.PackageManager
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AddPhotoAlternate
import androidx.compose.material.icons.filled.PhotoCamera
import androidx.compose.material.icons.filled.PhotoLibrary
import androidx.compose.material.icons.filled.Videocam
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.ui.components.GymOutlinedButton
import java.io.File
import java.io.IOException
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Takes a photo or video with the camera app or picks one from the photos of the device. The camera
 * app needs no permission of this app. [onAdded] receives the name of the stored file.
 */
@Composable
fun AddMediaButton(
    storage: LocalMediaStorage,
    isAdding: Boolean,
    onAddingChange: (Boolean) -> Unit,
    onAdded: (String) -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val hasCamera =
        remember(context) {
            context.packageManager.hasSystemFeature(PackageManager.FEATURE_CAMERA_ANY)
        }
    var isOpen by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<Int?>(null) }
    var captured by remember { mutableStateOf<File?>(null) }

    fun add(store: () -> String) {
        scope.launch {
            onAddingChange(true)
            error = null
            var stored: String? = null
            try {
                withContext(Dispatchers.IO) { stored = store() }
                stored?.let(onAdded)
                stored = null
            } catch (_: IOException) {
                error = R.string.media_add_failed
            } catch (_: SecurityException) {
                error = R.string.media_add_failed
            } finally {
                // Only still set when the editor was closed in the meantime.
                stored?.let(storage::delete)
                onAddingChange(false)
            }
        }
    }

    fun addCaptured() {
        val file = captured ?: return
        captured = null
        // Empty when the camera was closed without a result.
        if (file.length() == 0L) {
            file.delete()
            return
        }
        add {
            try {
                file.inputStream().use { storage.save(it, file.extension) }
            } finally {
                file.delete()
            }
        }
    }

    val library =
        rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
            if (uri != null) {
                add {
                    val resolver = context.contentResolver
                    val extension = LocalMediaStorage.fileExtension(resolver.getType(uri))
                    resolver.openInputStream(uri)?.use { storage.save(it, extension) }
                        ?: throw IOException("The file cannot be opened")
                }
            }
        }
    // Some camera apps report no success for a file they wrote, so the file decides.
    val photoCamera =
        rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { addCaptured() }
    val videoCamera =
        rememberLauncherForActivityResult(ActivityResultContracts.CaptureVideo()) { addCaptured() }

    fun openCamera(fileExtension: String, launch: (Uri) -> Unit) {
        error = null
        runCatching {
                val file = newCameraFile(context, fileExtension)
                captured = file
                launch(FileProvider.getUriForFile(context, "${context.packageName}.files", file))
            }
            .onFailure {
                captured = null
                error = R.string.media_no_camera
            }
    }

    fun openLibrary() {
        error = null
        library.launch(
            PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageAndVideo)
        )
    }

    Box {
        GymOutlinedButton(
            onClick = { if (hasCamera) isOpen = true else openLibrary() },
            enabled = !isAdding,
            modifier = Modifier.fillMaxWidth(),
        ) {
            if (isAdding) {
                CircularProgressIndicator(strokeWidth = 2.dp, modifier = Modifier.size(20.dp))
            } else {
                Icon(Icons.Filled.AddPhotoAlternate, contentDescription = null)
            }
            Spacer(Modifier.width(6.dp))
            Text(stringResource(if (isAdding) R.string.media_adding else R.string.media_add))
        }
        DropdownMenu(expanded = isOpen, onDismissRequest = { isOpen = false }) {
            @Composable
            fun Entry(text: Int, icon: ImageVector, onClick: () -> Unit) {
                DropdownMenuItem(
                    text = { Text(stringResource(text)) },
                    leadingIcon = { Icon(icon, contentDescription = null) },
                    onClick = {
                        isOpen = false
                        onClick()
                    },
                )
            }
            Entry(R.string.media_add_photo, Icons.Filled.PhotoCamera) {
                openCamera("jpg", photoCamera::launch)
            }
            Entry(R.string.media_add_video, Icons.Filled.Videocam) {
                openCamera("mp4", videoCamera::launch)
            }
            Entry(R.string.media_add_library, Icons.Filled.PhotoLibrary) { openLibrary() }
        }
    }
    error?.let {
        Text(
            stringResource(it),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.error,
            modifier = Modifier.padding(top = 6.dp),
        )
    }
}

/** The camera app writes into this file. Files of an interrupted recording are removed first. */
private fun newCameraFile(context: Context, fileExtension: String): File {
    val directory = File(context.cacheDir, "camera")
    directory.deleteRecursively()
    directory.mkdirs()
    return File(directory, "${UUID.randomUUID()}.$fileExtension")
}
