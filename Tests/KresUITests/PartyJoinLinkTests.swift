import Foundation
import Testing
@testable import KresUI

@Suite("PartyJoinLink")
struct PartyJoinLinkTests {
    @Test("Preserves a full http party link verbatim")
    func preservesFullLink() {
        let url = PartyJoinLink.resolve(linkOrAddress: "http://192.168.1.10:26538/#party=abc123")
        #expect(url?.absoluteString == "http://192.168.1.10:26538/#party=abc123")
    }

    @Test("Adds http scheme, default port, and fragment for bare host IP with code")
    func addsDefaultPortAndCode() {
        let url = PartyJoinLink.resolve(linkOrAddress: "192.168.1.10", code: "xyz789")
        #expect(url?.absoluteString == "http://192.168.1.10:26538/#party=xyz789")
    }

    @Test("Keeps explicit port and appends code")
    func keepsExplicitPort() {
        let url = PartyJoinLink.resolve(linkOrAddress: "10.0.0.5:3000", code: "room42")
        #expect(url?.absoluteString == "http://10.0.0.5:3000/#party=room42")
    }

    @Test("Trims surrounding whitespace")
    func trimsWhitespace() {
        let url = PartyJoinLink.resolve(linkOrAddress: "  192.168.1.10  ", code: "  abc  ")
        #expect(url?.absoluteString == "http://192.168.1.10:26538/#party=abc")
    }

    @Test("Rejects unsafe or invalid inputs")
    func rejectsInvalidInputs() {
        #expect(PartyJoinLink.resolve(linkOrAddress: "file:///etc/passwd") == nil)
        #expect(PartyJoinLink.resolve(linkOrAddress: "javascript:alert(1)") == nil)
        #expect(PartyJoinLink.resolve(linkOrAddress: "") == nil)
        #expect(PartyJoinLink.resolve(linkOrAddress: "192.168.1.10 bad") == nil)
    }
}
