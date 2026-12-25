import Foundation
import Testing

@testable import GymCore

@Suite("Reference video links")
struct ReferenceVideoLinkTests {
    /// The link of a variant after a backup with `text` as its link was imported.
    private func importedLink(_ text: String) throws -> String? {
        let json = """
            {"formatVersion":1,"exportedAt":"2026-12-20T00:00:00Z","weightUnit":"kg","variants":[
            {"id":"33333333-3333-3333-3333-333333333333","exerciseId":"22222222-2222-2222-2222-222222222222",
            "equipment":"Machine","weightKind":"absolute","externalVideoURL":"\(text)"}]}
            """
        let variant = try #require(try BackupCodec.decode(Data(json.utf8)).variants.first)
        return variant.externalVideoURL?.absoluteString
    }

    @Test(
        "a link that is no web address is dropped when a backup is imported",
        arguments: [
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
    func importDropsOtherLinks(text: String) throws {
        #expect(try importedLink(text) == nil)
    }

    @Test(
        "a web address is kept when a backup is imported, and a missing scheme becomes https",
        arguments: [
            ("https://www.youtube.com/watch?v=abc", "https://www.youtube.com/watch?v=abc"),
            ("http://192.168.0.10/video.mp4", "http://192.168.0.10/video.mp4"),
            ("youtube.com/watch?v=abc", "https://youtube.com/watch?v=abc"),
            ("example.com:8080/a", "https://example.com:8080/a"),
            ("HTTPS://Example.com/Video", "https://Example.com/Video"),
        ]
    )
    func importKeepsWebLinks(text: String, expected: String) throws {
        #expect(try importedLink(text) == expected)
    }

    @Test(
        "an empty link and a web address can be saved, any other text cannot",
        arguments: [
            ("", true),
            ("  ", true),
            ("https://example.com/video", true),
            ("example.com/video", true),
            ("tel:+431234567", false),
            ("example.com@example.org/video", false),
            ("video", false),
        ]
    )
    func validity(text: String, isValid: Bool) {
        #expect(ReferenceVideoLink.isValid(text) == isValid)
    }

    @Test("spaces around a link are ignored")
    func trimsSpaces() {
        #expect(
            ReferenceVideoLink.url(from: "  www.example.com/a \n")?.absoluteString
                == "https://www.example.com/a"
        )
    }

    @Test("a variant keeps a web address and drops any other link")
    func variantKeepsOnlyWebLinks() {
        let web = Variant(
            exerciseId: UUID(),
            equipment: "Machine",
            externalVideoURL: URL(string: "https://example.com/video")
        )
        let other = Variant(
            exerciseId: UUID(),
            equipment: "Machine",
            externalVideoURL: URL(string: "tel:+431234567")
        )

        #expect(web.externalVideoURL?.absoluteString == "https://example.com/video")
        #expect(other.externalVideoURL == nil)
    }
}
