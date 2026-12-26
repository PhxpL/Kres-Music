import Foundation
import Testing
@testable import RushCore

@Suite("Update notice")
struct UpdateCheckerTests {
    @Test("Only a higher version number is newer", arguments: [
        ("v1.2.1", "1.2.0", true), ("v1.10.0", "1.9.9", true), ("v2.0", "1.9.9", true),
        ("v1.2.0", "1.2.0", false), ("v1.2.0-hotfix", "1.2.0", false), ("v1.2", "1.2.0", false),
        ("v1.1.9", "1.2.0", false), ("nightly", "1.2.0", false), ("", "1.2.0", false)
    ])
    func testOrder(tag: String, current: String, expected: Bool) {
        #expect(UpdateChecker.isNewer(tag, than: current) == expected)
    }

    private func answer(_ json: String, status: Int = 200) -> UpdateChecker.Load {
        { request in
            #expect(request.url?.absoluteString == "https://api.github.com/repos/PhxpL/Kres-Music/releases/latest")
            return (Data(json.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
    }

    @Test("A newer release is reported with its page")
    func testNewer() async throws {
        let json = #"{"tag_name":"v1.3.0","html_url":"https://github.com/PhxpL/Kres-Music/releases/tag/v1.3.0"}"#
        let release = try await UpdateChecker(load: answer(json)).newerRelease(than: "1.2.1")
        #expect(release?.version == "1.3.0")
        #expect(release?.page.absoluteString == "https://github.com/PhxpL/Kres-Music/releases/tag/v1.3.0")
    }

    @Test("The current release is not an update")
    func testCurrent() async throws {
        let json = #"{"tag_name":"v1.3.0","html_url":"https://github.com/PhxpL/Kres-Music/releases/tag/v1.3.0"}"#
        #expect(try await UpdateChecker(load: answer(json)).newerRelease(than: "1.3.0") == nil)
    }

    @Test("A page outside the project is never offered", arguments: [
        "https://evil.example/PhxpL/Kres-Music/releases/tag/v9", "http://github.com/PhxpL/Kres-Music/releases/tag/v9",
        "https://github.com/other/app/releases/tag/v9", "https://github.com.evil.example/PhxpL/Kres-Music/releases/v9"
    ])
    func testForeignPage(page: String) async {
        let checker = UpdateChecker(load: answer(#"{"tag_name":"v9.0.0","html_url":"\#(page)"}"#))
        await #expect(throws: UpdateChecker.Failure.self) { try await checker.newerRelease(than: "1.0.0") }
    }

    @Test("A refused request is an error, not \"up to date\"")
    func testRefused() async {
        await #expect(throws: UpdateChecker.Failure.self) {
            try await UpdateChecker(load: answer("{}", status: 403)).newerRelease(than: "1.0.0")
        }
    }
}
