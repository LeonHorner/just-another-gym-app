package at.leonhorner.justanothergymapp.data

import android.content.Context
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.webkit.MimeTypeMap
import androidx.annotation.OptIn
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.Presentation
import androidx.media3.transformer.Composition
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.Transformer
import java.io.File
import java.util.UUID
import kotlin.coroutines.resume
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext

/**
 * What a backup with photos and videos does with the media. The files on the device never change.
 */
data class MediaBackupOptions(
    val reducesVideos: Boolean = false,
    /** Writes photos as JPEG and videos as H.264, which other devices can show too. */
    val convertsFormats: Boolean = false,
)

/** Writes smaller or more widely supported copies of photos and videos for a backup. */
class MediaConverter(private val context: Context) {
    /**
     * A copy of [source] in [directory], or `null` when the original is to be used: because
     * [options] do not ask for a copy, because it would not be smaller, or because the file cannot
     * be converted.
     */
    suspend fun copy(source: File, options: MediaBackupOptions, directory: File): File? {
        val extension = source.extension.lowercase()
        val type = MimeTypeMap.getSingleton().getMimeTypeFromExtension(extension).orEmpty()
        return when {
            type.startsWith("image/") ->
                if (options.convertsFormats && extension !in supportedImageExtensions)
                    writeJpeg(source, directory)
                else null
            type.startsWith("video/") -> writeVideo(source, options, directory)
            else -> null
        }
    }

    private suspend fun writeJpeg(source: File, directory: File): File? =
        withContext(Dispatchers.IO) {
            val target = File(directory, "${UUID.randomUUID()}.jpg")
            runCatching {
                // Applies the orientation of the photo.
                val image =
                    ImageDecoder.decodeBitmap(ImageDecoder.createSource(source)) { decoder, _, _ ->
                        decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                    }
                target.outputStream().use {
                    check(image.compress(Bitmap.CompressFormat.JPEG, 90, it))
                }
                target
            }
                .getOrElse {
                    target.delete()
                    null
                }
        }

    private suspend fun writeVideo(
        source: File,
        options: MediaBackupOptions,
        directory: File,
    ): File? {
        val needsConversion =
            options.convertsFormats && !withContext(Dispatchers.IO) { isH264(source) }
        if (!needsConversion && !options.reducesVideos) return null
        val height =
            if (options.reducesVideos) withContext(Dispatchers.IO) { reducedHeight(source) }
            else null
        val target = File(directory, "${UUID.randomUUID()}.mp4")
        val isWritten = export(source, target, height)
        if (isWritten && (needsConversion || target.length() < source.length())) return target
        target.delete()
        return null
    }

    /**
     * The library needs one thread with a looper for all calls and does its work on threads of its
     * own.
     */
    @OptIn(UnstableApi::class)
    private suspend fun export(source: File, target: File, height: Int?): Boolean =
        withContext(Dispatchers.Main) {
            suspendCancellableCoroutine { continuation ->
                val transformer =
                    Transformer.Builder(context)
                        .setVideoMimeType(MimeTypes.VIDEO_H264)
                        .setAudioMimeType(MimeTypes.AUDIO_AAC)
                        .addListener(
                            object : Transformer.Listener {
                                override fun onCompleted(
                                    composition: Composition,
                                    exportResult: ExportResult,
                                ) {
                                    if (continuation.isActive) continuation.resume(true)
                                }

                                override fun onError(
                                    composition: Composition,
                                    exportResult: ExportResult,
                                    exportException: ExportException,
                                ) {
                                    if (continuation.isActive) continuation.resume(false)
                                }
                            }
                        )
                        .build()
                val effects =
                    Effects(emptyList(), listOfNotNull(height?.let(Presentation::createForHeight)))
                val item =
                    EditedMediaItem.Builder(MediaItem.fromUri(Uri.fromFile(source)))
                        .setEffects(effects)
                        .build()
                continuation.invokeOnCancellation {
                    context.mainExecutor.execute(transformer::cancel)
                }
                transformer.start(item, target.path)
            }
        }

    private fun isH264(source: File): Boolean {
        val extractor = MediaExtractor()
        return try {
            extractor.setDataSource(source.path)
            val types =
                (0 until extractor.trackCount)
                    .mapNotNull { extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME) }
                    .filter { it.startsWith("video/") }
            types.isNotEmpty() && types.all { it == MediaFormat.MIMETYPE_VIDEO_AVC }
        } catch (_: Exception) {
            false
        } finally {
            extractor.release()
        }
    }

    private fun reducedHeight(source: File): Int? {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(source.path)
            fun number(key: Int): Int = retriever.extractMetadata(key)?.toIntOrNull() ?: 0
            val isRotated = number(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION) % 180 != 0
            val width = number(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)
            val height = number(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)
            if (isRotated) reducedHeight(height, width) else reducedHeight(width, height)
        } catch (_: Exception) {
            null
        } finally {
            retriever.release()
        }
    }

    companion object {
        /** Formats that iOS and Android show without a conversion. */
        private val supportedImageExtensions = setOf("jpg", "jpeg", "png", "gif", "webp")
        private const val LONG_SIDE = 1280
        private const val SHORT_SIDE = 720

        /**
         * The height of a shown video of [width] × [height] that fits 1280 × 720, or `null` when it
         * fits already.
         */
        fun reducedHeight(width: Int, height: Int): Int? {
            if (width <= 0 || height <= 0) return null
            val scale =
                min(
                    LONG_SIDE.toDouble() / max(width, height),
                    SHORT_SIDE.toDouble() / min(width, height),
                )
            // Video encoders need even sizes.
            return if (scale >= 1) null else (height * scale / 2).roundToInt() * 2
        }
    }
}
