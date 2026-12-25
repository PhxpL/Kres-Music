import CryptoKit
import Foundation
import Testing
@testable import RushCore

@Suite("Keys for KresMusic Pro")
struct ProLicenseTests {
    private let mine = Curve25519.Signing.PrivateKey()

    @Test("A signed key opens, also after a mail program broke its line")
    func opens() throws {
        let key = try ProLicense.key(number: 0x0102_0304_0506_0708, privateKey: mine)
        #expect(ProLicense(key: key, publicKey: mine.publicKey)?.number == 0x0102_0304_0506_0708)
        let broken = "  " + key.prefix(40) + "\n " + key.dropFirst(40) + "\n"
        #expect(ProLicense(key: broken, publicKey: mine.publicKey) != nil)
    }

    @Test("A key that was changed, cut or signed by someone else does not")
    func refuses() throws {
        let key = try ProLicense.key(number: 7, privateKey: mine)
        #expect(ProLicense(key: key, publicKey: Curve25519.Signing.PrivateKey().publicKey) == nil)
        #expect(ProLicense(key: String(key.dropLast(4)), publicKey: mine.publicKey) == nil)
        #expect(ProLicense(key: key.replacing("KRES-A", with: "KRES-B"), publicKey: mine.publicKey) == nil)
        for text in ["", "KRES-", "hello", "KRES-****"] {
            #expect(ProLicense(key: text, publicKey: mine.publicKey) == nil)
        }
    }
}
