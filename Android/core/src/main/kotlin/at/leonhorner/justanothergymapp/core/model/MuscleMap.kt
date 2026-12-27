package at.leonhorner.justanothergymapp.core.model

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/** The figure that shows the trained muscles, defined by `spec/muscle-map.json`. */
@Serializable
data class MuscleMap(val width: Float, val height: Float, val front: Side, val back: Side) {
    /**
     * One side of the body. Outlines are SVG paths in the coordinates of the map, [muscles] by the
     * stored English name of the muscle group.
     */
    @Serializable data class Side(val body: String, val muscles: Map<String, String>)

    companion object {
        private const val RESOURCE = "muscle-map.json"

        /** The figure that ships with the app. */
        val bundled: MuscleMap by lazy {
            val stream =
                checkNotNull(MuscleMap::class.java.classLoader?.getResourceAsStream(RESOURCE)) {
                    "$RESOURCE is missing from the build"
                }
            Json.decodeFromString(
                serializer(),
                stream.use { it.readBytes().toString(Charsets.UTF_8) },
            )
        }
    }
}
