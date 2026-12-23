import Foundation
import Testing

@testable import JustAnotherGymApp

@Suite("App version")
struct AppVersionTests {
    @Test("a beta shows its suffix and the build number")
    func betaVersion() {
        let info: [String: Any] = [
            "AppDisplayVersion": "1.0.0-beta.2",
            "CFBundleShortVersionString": "1.0.0",
            "CFBundleVersion": "318",
        ]

        #expect(AppVersion.label(infoDictionary: info) == "1.0.0-beta.2 (318)")
    }

    @Test("the marketing version is used when there is no display version")
    func fallsBackToMarketingVersion() {
        let info: [String: Any] = ["CFBundleShortVersionString": "1.0.0", "CFBundleVersion": "318"]

        #expect(AppVersion.label(infoDictionary: info) == "1.0.0 (318)")
    }

    @Test("a build outside a release is marked as a development build")
    func bundleOfThisBuild() throws {
        let info = try #require(Bundle.main.infoDictionary)
        let marketingVersion = try #require(info["CFBundleShortVersionString"] as? String)
        let build = try #require(info["CFBundleVersion"] as? String)

        #expect(AppVersion.label(infoDictionary: info) == "\(marketingVersion)-dev (\(build))")
    }
}
