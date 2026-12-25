package at.leonhorner.justanothergymapp.data

/**
 * Attachments while a variant is edited. Files are only deleted once the edit is saved or
 * discarded.
 */
data class AttachmentDraft(
    private val saved: List<String>,
    val current: List<String> = saved,
    private val added: List<String> = emptyList(),
) {
    val hasChanges: Boolean
        get() = current != saved

    val obsoleteAfterSaving: List<String>
        get() = (saved + added).filter { it !in current }

    val obsoleteAfterDiscarding: List<String>
        get() = added

    fun add(filename: String) = copy(current = current + filename, added = added + filename)

    fun remove(filename: String) = copy(current = current - filename)
}
