package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.export.BackupCodec
import at.leonhorner.justanothergymapp.core.model.ReferenceVideoLink
import at.leonhorner.justanothergymapp.core.model.Variant
import java.util.UUID
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Test
import org.junit.jupiter.params.ParameterizedTest
import org.junit.jupiter.params.provider.CsvSource
import org.junit.jupiter.params.provider.ValueSource

class ReferenceVideoLinkTests {
    /** The link of a variant after a backup with [text] as its link was imported. */
    private fun importedLink(text: String): String? {
        val json =
            """
            {"formatVersion":1,"exportedAt":"2026-12-20T00:00:00Z","weightUnit":"kg","variants":[
            {"id":"33333333-3333-3333-3333-333333333333","exerciseId":"22222222-2222-2222-2222-222222222222",
            "equipment":"Machine","weightKind":"absolute","externalVideoURL":"$text"}]}
        """
                .trimIndent()
        return BackupCodec.decode(json).snapshot.variants.single().externalVideoURL
    }

    @ParameterizedTest
    @ValueSource(
        strings =
            [
                "tel:+431234567",
                "sms:123",
                "mailto:someone@example.com",
                "shortcuts://run-shortcut?name=x",
                "file:///etc/hosts",
                "ftp://example.com/video",
                "https://",
                "video",
                "see my notes",
                "",
            ]
    )
    fun aLinkThatIsNoWebAddressIsDroppedWhenABackupIsImported(text: String) {
        assertNull(importedLink(text))
    }

    @ParameterizedTest
    @CsvSource(
        "https://www.youtube.com/watch?v=abc, https://www.youtube.com/watch?v=abc",
        "http://192.168.0.10/video.mp4, http://192.168.0.10/video.mp4",
        "youtube.com/watch?v=abc, https://youtube.com/watch?v=abc",
        "example.com:8080/a, https://example.com:8080/a",
        "HTTPS://Example.com/Video, https://Example.com/Video",
    )
    fun aWebAddressIsKeptWhenABackupIsImportedAndAMissingSchemeBecomesHttps(
        text: String,
        expected: String,
    ) {
        assertEquals(expected, importedLink(text))
    }

    @ParameterizedTest
    @CsvSource(
        "'', true",
        "'  ', true",
        "https://example.com/video, true",
        "example.com/video, true",
        "tel:+431234567, false",
        "example.com@example.org/video, false",
        "video, false",
    )
    fun anEmptyLinkAndAWebAddressCanBeSavedAnyOtherTextCannot(text: String, isValid: Boolean) {
        assertEquals(isValid, ReferenceVideoLink.isValid(text))
    }

    @Test
    fun spacesAroundALinkAreIgnored() {
        assertEquals("https://www.example.com/a", ReferenceVideoLink.url("  www.example.com/a \n"))
    }

    @Test
    fun theHostShowsWhereALinkLeads() {
        assertEquals(
            "www.youtube.com",
            ReferenceVideoLink.host("https://www.youtube.com/watch?v=abc"),
        )
        assertEquals("example.com", ReferenceVideoLink.host("https://example.com:8080/a"))
    }

    @Test
    fun aVariantKeepsAWebAddressAndDropsAnyOtherLink() {
        val web =
            Variant(
                exerciseId = UUID.randomUUID(),
                equipment = "Machine",
                externalVideoURL = "https://example.com/video",
            )
        val other =
            Variant(
                exerciseId = UUID.randomUUID(),
                equipment = "Machine",
                externalVideoURL = "tel:+431234567",
            )

        assertEquals("https://example.com/video", web.normalized().externalVideoURL)
        assertNull(other.normalized().externalVideoURL)
    }
}
