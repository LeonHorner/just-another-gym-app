package at.leonhorner.justanothergymapp.data

import at.leonhorner.justanothergymapp.core.model.ImageCrop

/**
 * Attachments while a variant is edited. Files are only deleted once the edit is saved or
 * discarded.
 */
data class AttachmentDraft(
    private val saved: List<String>,
    private val savedMainImage: MainImage? = null,
    val current: List<String> = saved,
    val mainImage: MainImage? = savedMainImage,
    private val added: List<String> = emptyList(),
) {
    val hasChanges: Boolean
        get() = current != saved || mainImage != savedMainImage

    val obsoleteAfterSaving: List<String>
        get() = (saved + added).filter { it !in current }

    val obsoleteAfterDiscarding: List<String>
        get() = added

    fun add(filename: String) = copy(current = current + filename, added = added + filename)

    fun remove(filename: String) =
        copy(
            current = current - filename,
            mainImage = mainImage?.takeIf { it.filename != filename },
        )

    /** Makes the photo the main image, or leaves the variant without one if it was. */
    fun toggleMainImage(filename: String) =
        copy(mainImage = if (mainImage?.filename == filename) null else MainImage(filename))

    fun cropMainImage(crop: ImageCrop) = copy(mainImage = mainImage?.copy(crop = crop))
}
