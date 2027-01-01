package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.ImageCrop
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.data.AttachmentDraft
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.data.MainImage
import at.leonhorner.justanothergymapp.data.MediaBackupArchive
import java.io.File
import java.time.Instant
import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir

class MainImageTests {
    @TempDir lateinit var folder: File

    private val crop = ImageCrop(zoom = 2.0, centerX = 0.25, centerY = 0.75)
    private val exercise = Exercise(name = "Leg Press")
    private val store by lazy { storeIn("data").also { it.saveExercise(exercise) } }

    private fun storeIn(name: String): GymStore {
        val data = File(folder, name).apply { mkdirs() }
        return GymStore(
            GymLocalStorage(data),
            LocalMediaStorage(data),
            { Instant.parse("2027-01-01T10:00:00Z") },
        )
    }

    private fun aPhoto() = store.mediaStorage.save("a photo".byteInputStream(), "jpg")

    private fun variantWithMainImage(
        equipment: String,
        photo: String = aPhoto(),
        id: UUID = UUID.randomUUID(),
    ) =
        store.saveVariant(
            Variant(id = id, exerciseId = exercise.id, equipment = equipment),
            localMediaFilenames = listOf(photo),
            mainImage = MainImage(photo, crop),
        )

    private fun mainImageOf(variant: Variant) = store.state.value.mainImageByVariant[variant.id]

    @Test
    fun aPhotoIsChosenReplacedAndClearedInTheDraft() {
        val draft = AttachmentDraft(listOf("a.jpg", "b.jpg"))

        val chosen = draft.toggleMainImage("a.jpg").cropMainImage(crop)
        val replaced = chosen.toggleMainImage("b.jpg")

        assertEquals(MainImage("a.jpg", crop), chosen.mainImage)
        assertTrue(chosen.hasChanges)
        assertEquals(MainImage("b.jpg"), replaced.mainImage)
        assertNull(replaced.toggleMainImage("b.jpg").mainImage)
    }

    @Test
    fun removingTheChosenPhotoClearsTheChoiceAndRemovingAnotherKeepsIt() {
        val draft = AttachmentDraft(listOf("a.jpg", "b.jpg"), MainImage("a.jpg", crop))

        assertFalse(draft.hasChanges)
        assertNull(draft.remove("a.jpg").mainImage)
        assertEquals(MainImage("a.jpg", crop), draft.remove("b.jpg").mainImage)
    }

    @Test
    fun theMainImageIsStoredAndStaysWhenOnlyTheVariantChanges() {
        val variant = variantWithMainImage("Machine")
        val saved = mainImageOf(variant)

        store.saveVariant(variant.copy(settings = "Seat 4"))

        assertEquals(crop, saved?.crop)
        assertEquals(saved, storeIn("data").state.value.mainImageByVariant[variant.id])
    }

    @Test
    fun theMainImageIsClearedWithTheChoiceThePhotoAndTheVariant() {
        val photo = aPhoto()
        val cleared = variantWithMainImage("Machine", photo)
        store.saveVariant(cleared, localMediaFilenames = listOf(photo), mainImage = null)
        val deleted = variantWithMainImage("Barbell")
        store.deleteVariant(deleted.id)

        assertNull(mainImageOf(cleared))
        assertEquals(listOf(photo), store.mediaFilesOf(cleared.id))
        assertNull(mainImageOf(deleted))
    }

    @Test
    fun aMainImageWithoutItsFileIsNotAvailable() {
        val photo = aPhoto()
        val variant = variantWithMainImage("Machine", photo)
        assertEquals(setOf(variant.id), store.availableMainImages().keys)

        store.mediaStorage.delete(photo)

        assertTrue(store.availableMainImages().isEmpty())
    }

    @Test
    fun aMergeKeepsTheImageOfTheKeptVariantAndOtherwiseTakesAnother() {
        val kept = variantWithMainImage("Machine")
        val keptImage = mainImageOf(kept)
        val other = variantWithMainImage("Cable")
        val otherImage = mainImageOf(other)
        val plain = store.saveVariant(Variant(exerciseId = exercise.id, equipment = "Barbell"))

        assertTrue(store.mergeVariants(setOf(kept.id, other.id), kept.id, ""))
        assertEquals(keptImage, mainImageOf(kept))
        assertTrue(otherImage!!.filename in store.mediaFilesOf(kept.id))

        assertTrue(store.mergeVariants(setOf(plain.id, kept.id), plain.id, ""))
        assertEquals(keptImage, mainImageOf(plain))
    }

    @Test
    fun aBackupRestoresTheMainImageOnlyForAVariantWithoutOne() = runBlocking {
        val variant = variantWithMainImage("Machine")
        val snapshot = GymDataSnapshot(exercises = listOf(exercise), variants = listOf(variant))
        val archive =
            MediaBackupArchive.create(
                "{}",
                store.storedMediaFiles,
                File(folder, "export"),
                "backup.zip",
                { _, _ -> null },
            )
        suspend fun importInto(target: GymStore) =
            target.importBackup(
                snapshot,
                MediaBackupArchive.unpack(archive, target.storedMediaIds, File(folder, "import")),
            )
        val empty = storeIn("empty")
        val used = storeIn("used")
        used.saveExercise(exercise)
        val own = used.mediaStorage.save("own photo".byteInputStream(), "jpg")
        used.saveVariant(variant, listOf(own), MainImage(own))

        assertEquals(1, importInto(empty))
        assertEquals(1, importInto(used))

        val restored = empty.state.value.mainImageByVariant.getValue(variant.id)
        assertEquals(crop, restored.crop)
        assertEquals(listOf(restored.filename), empty.mediaFilesOf(variant.id))
        assertEquals(MainImage(own), used.state.value.mainImageByVariant[variant.id])
        assertEquals(2, used.mediaFilesOf(variant.id).size)
    }
}
