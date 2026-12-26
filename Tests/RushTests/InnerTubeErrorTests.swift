import Foundation
import Testing
@testable import RushCore

struct InnerTubeErrorTests {
    @Test func htmlErrorBodyIsNotShownToUsers() {
        let error = InnerTubeError.httpError(403, "<!DOCTYPE html><html><head><title>403</title></head><body>Blocked</body></html>")
        let description = error.localizedDescription
        #expect(description.contains("403"))
        #expect(!description.contains("<html"))
        #expect(!description.contains("<!DOCTYPE"))
    }

    @Test func shortPlainTextErrorIsPreserved() {
        let error = InnerTubeError.httpError(400, "Bad request")
        #expect(error.localizedDescription.contains("400"))
        #expect(error.localizedDescription.contains("Bad request"))
    }
}
