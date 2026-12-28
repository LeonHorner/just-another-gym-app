package at.leonhorner.justanothergymapp.data

import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.media.MediaMetadataRetriever
import java.io.File
import java.time.Duration
import kotlin.math.max
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** What a file looks like: the photo or the first picture of a video. */
class MediaPreview(
    val image: Bitmap,
    /** `null` for a photo. */
    val duration: Duration? = null,
) {
    companion object {
        /**
         * Reads the file no larger than [maximumSize] pixels, because a photo of the camera takes
         * about 50 MB in full size. Returns `null` when it cannot be read.
         */
        suspend fun load(file: File, maximumSize: Int): MediaPreview? =
            withContext(Dispatchers.IO) {
                runCatching {
                        if (LocalMediaStorage.isVideo(file.name)) loadVideo(file, maximumSize)
                        else loadPhoto(file, maximumSize)
                    }
                    .getOrNull()
            }

        private fun loadPhoto(file: File, maximumSize: Int) =
            MediaPreview(
                // Applies the orientation of the photo.
                ImageDecoder.decodeBitmap(ImageDecoder.createSource(file)) { decoder, info, _ ->
                    val scale = maximumSize.toDouble() / max(info.size.width, info.size.height)
                    if (scale < 1) {
                        decoder.setTargetSize(
                            max(1, (info.size.width * scale).roundToInt()),
                            max(1, (info.size.height * scale).roundToInt()),
                        )
                    }
                }
            )

        private fun loadVideo(file: File, maximumSize: Int): MediaPreview? {
            val retriever = MediaMetadataRetriever()
            return try {
                retriever.setDataSource(file.path)
                val milliseconds =
                    retriever
                        .extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                        ?.toLongOrNull() ?: 0
                retriever
                    .getScaledFrameAtTime(
                        0,
                        MediaMetadataRetriever.OPTION_CLOSEST_SYNC,
                        maximumSize,
                        maximumSize,
                    )
                    ?.let { MediaPreview(it, Duration.ofMillis(milliseconds)) }
            } finally {
                retriever.release()
            }
        }
    }
}
