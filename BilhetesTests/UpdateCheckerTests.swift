import Foundation
import Testing
@testable import Bilhetes

struct AppVersionTests {
    @Test func readsTagsAndBundleVersions() {
        #expect(AppVersion("v1.2.3")?.parts == [1, 2, 3])
        #expect(AppVersion("1.0")?.parts == [1, 0])
        #expect(AppVersion(" V2 ")?.parts == [2])
    }

    @Test func rejectsWhatIsNotAVersion() {
        #expect(AppVersion("") == nil)
        #expect(AppVersion("v") == nil)
        #expect(AppVersion("1.0-beta") == nil)
        #expect(AppVersion("1..2") == nil)
    }

    @Test func comparesPartByPart() throws {
        let v = { (text: String) throws -> AppVersion in try #require(AppVersion(text)) }
        #expect(try v("1.0") == v("1.0.0"))
        #expect(try v("1.10") > v("1.9"))
        #expect(try v("2.0") > v("1.99.9"))
        #expect(try v("1.0.1") > v("1.0"))
        #expect(try !(v("1.0") < v("1.0.0")))
    }
}

struct UpdateCheckResultTests {
    let page = URL(string: "https://github.com/Samuel-Rodrigues/Bilhetes/releases/tag/v1.1")!

    @Test func newerReleaseIsAvailable() throws {
        let release = ReleaseInfo(tagName: "v1.1", pageURL: page)
        let result = UpdateCheckResult.evaluate(release, current: try #require(AppVersion("1.0")))
        #expect(result == .available(try #require(AppVersion("1.1")), page: page))
    }

    @Test func sameOrOlderReleaseIsUpToDate() throws {
        let current = try #require(AppVersion("1.1"))
        #expect(UpdateCheckResult.evaluate(ReleaseInfo(tagName: "v1.1", pageURL: page), current: current) == .upToDate)
        #expect(UpdateCheckResult.evaluate(ReleaseInfo(tagName: "v1.0.9", pageURL: page), current: current) == .upToDate)
        #expect(UpdateCheckResult.evaluate(ReleaseInfo(tagName: "nightly", pageURL: page), current: current) == .upToDate)
    }

    @Test func noReleaseYet() throws {
        #expect(UpdateCheckResult.evaluate(nil, current: try #require(AppVersion("1.0"))) == .noReleases)
    }

    @Test func decodesGitHubsAnswer() throws {
        let json = #"{"tag_name": "v1.1", "html_url": "https://github.com/Samuel-Rodrigues/Bilhetes/releases/tag/v1.1", "draft": false, "assets": []}"#
        let release = try JSONDecoder().decode(ReleaseInfo.self, from: Data(json.utf8))
        #expect(release == ReleaseInfo(tagName: "v1.1", pageURL: page))
    }
}
