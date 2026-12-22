package at.leonhorner.justanothergymapp.core.model

import kotlinx.serialization.KSerializer
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import java.time.Instant
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.time.format.DateTimeParseException
import java.time.temporal.ChronoUnit
import java.util.UUID

/**
 * Serializes [UUID] values as standard hyphenated strings and parses both uppercase (iOS)
 * and lowercase (Android) UUID representations identically.
 */
object UuidSerializer : KSerializer<UUID> {
    override val descriptor: SerialDescriptor =
        PrimitiveSerialDescriptor("UUID", PrimitiveKind.STRING)

    override fun serialize(encoder: Encoder, value: UUID) {
        encoder.encodeString(value.toString())
    }

    override fun deserialize(decoder: Decoder): UUID {
        return UUID.fromString(decoder.decodeString().trim())
    }
}

/**
 * Serializes [Instant] values as UTC ISO-8601 strings without fractional seconds
 * (matching Swift `BackupCodec.formatISO8601UTC`), and parses both standard and
 * fractional-second ISO-8601 timestamps on decode.
 */
object InstantIso8601Serializer : KSerializer<Instant> {
    private val utcFormatter: DateTimeFormatter =
        DateTimeFormatter.ISO_INSTANT.withZone(ZoneOffset.UTC)

    override val descriptor: SerialDescriptor =
        PrimitiveSerialDescriptor("InstantIso8601", PrimitiveKind.STRING)

    override fun serialize(encoder: Encoder, value: Instant) {
        encoder.encodeString(formatUtc(value))
    }

    override fun deserialize(decoder: Decoder): Instant {
        val raw = decoder.decodeString()
        return parse(raw) ?: throw IllegalArgumentException("Invalid ISO 8601 timestamp: $raw")
    }

    fun formatUtc(instant: Instant): String =
        utcFormatter.format(instant.truncatedTo(ChronoUnit.SECONDS))

    fun parse(raw: String): Instant? {
        val trimmed = raw.trim()
        if (trimmed.isEmpty()) return null
        return try {
            Instant.parse(trimmed)
        } catch (_: DateTimeParseException) {
            try {
                java.time.OffsetDateTime.parse(trimmed).toInstant()
            } catch (_: DateTimeParseException) {
                null
            }
        }
    }
}
