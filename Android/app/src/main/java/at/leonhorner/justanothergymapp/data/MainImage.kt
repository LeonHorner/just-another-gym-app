package at.leonhorner.justanothergymapp.data

import at.leonhorner.justanothergymapp.core.model.ImageCrop
import kotlinx.serialization.Serializable

/** The photo that stands for a variant, with the part of it that is shown. */
@Serializable data class MainImage(val filename: String, val crop: ImageCrop = ImageCrop.Default)
