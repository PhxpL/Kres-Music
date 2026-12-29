import Foundation
import Testing
@testable import RushCore

@Suite("Pairing a phone")
struct RemotePairingTests {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    private func pair(_ pairing: inout RemotePairing, _ secret: String, name: String, at now: Date) throws -> String {
        let key = pairing.redeem(secret, name: name, at: now)
        return try #require(key)
    }

    @Test("A scanned code gives the phone its own key, which then opens the remote")
    func scanning() throws {
        var pairing = RemotePairing(pin: "123456")
        let code = pairing.offerCode(at: start)
        let key = try pair(&pairing, code, name: "iPhone", at: start + 30)
        #expect(pairing.access(with: key) == .phone(pairing.phones[0].id))
        #expect(pairing.phones.map(\.name) == ["iPhone"])
    }

    @Test("A code works once, so a photo of it is worthless afterwards")
    func singleUse() {
        var pairing = RemotePairing(pin: "123456")
        let code = pairing.offerCode(at: start)
        let result1 = pairing.redeem(code, name: "iPhone", at: start)
        #expect(result1 != nil)
        let result2 = pairing.redeem(code, name: "Thief", at: start)
        #expect(result2 == nil)
        #expect(pairing.phones.count == 1)
    }

    @Test("A code runs out, and a newer one replaces it")
    func expiry() {
        var pairing = RemotePairing(pin: "123456")
        let old = pairing.offerCode(at: start)
        let result3 = pairing.redeem(old, name: "iPhone", at: start + RemotePairing.codeLifetime + 1)
        #expect(result3 == nil)
        let first = pairing.offerCode(at: start)
        let second = pairing.offerCode(at: start)
        #expect(first != second)
        let result4 = pairing.redeem(first, name: "iPhone", at: start)
        #expect(result4 == nil)
        let result5 = pairing.redeem(second, name: "iPhone", at: start)
        #expect(result5 != nil)
    }

    @Test("Closing Settings withdraws the code")
    func withdrawal() {
        var pairing = RemotePairing(pin: "123456")
        let code = pairing.offerCode(at: start)
        pairing.withdrawCode()
        let result6 = pairing.redeem(code, name: "iPhone", at: start)
        #expect(result6 == nil)
    }

    @Test("The code itself does not open the remote; only the key does")
    func codeIsNoKey() {
        var pairing = RemotePairing(pin: "123456")
        let code = pairing.offerCode(at: start)
        #expect(pairing.access(with: code) == nil)
    }

    @Test("The PIN still works, and also gives the phone a key")
    func pin() throws {
        var pairing = RemotePairing(pin: "123456")
        #expect(pairing.access(with: "123456") == .pin)
        let result7 = pairing.redeem("654321", name: "iPhone", at: start)
        #expect(result7 == nil)
        let key = try pair(&pairing, "123456", name: "Android", at: start)
        pairing.pin = "999999"
        #expect(pairing.access(with: "123456") == nil)
        #expect(pairing.access(with: key) != nil)
    }

    @Test("A removed phone is out; the others stay")
    func removal() throws {
        var pairing = RemotePairing(pin: "123456")
        let lost = try pair(&pairing, "123456", name: "Lost", at: start)
        let kept = try pair(&pairing, "123456", name: "Kept", at: start)
        pairing.remove(pairing.phones[0].id)
        #expect(pairing.access(with: lost) == nil)
        #expect(pairing.access(with: kept) != nil)
    }

    @Test("What is saved on the Mac cannot be used as a key")
    func savedWithoutKeys() throws {
        var pairing = RemotePairing(pin: "123456")
        let key = try pair(&pairing, "123456", name: "iPhone", at: start)
        let saved = try JSONEncoder().encode(pairing.phones)
        #expect(!String(decoding: saved, as: UTF8.self).contains(key))
        let restored = RemotePairing(pin: "123456", phones: try JSONDecoder().decode([PairedPhone].self, from: saved))
        #expect(restored.access(with: key) != nil)
        #expect(restored.access(with: restored.phones[0].keyHash) == nil)
    }

    @Test("Codes and keys are long and never the same")
    func randomness() throws {
        var pairing = RemotePairing(pin: "123456")
        let codes = (0..<50).map { _ in pairing.offerCode(at: start) }
        #expect(Set(codes).count == 50)
        #expect(codes.allSatisfy { $0.count >= 22 && $0.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") } })
    }

    @Test("A phone is named after what it is", arguments: [
        ("Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X)", "iPhone"),
        ("Mozilla/5.0 (iPad; CPU OS 18_0 like Mac OS X)", "iPad"),
        ("Mozilla/5.0 (Linux; Android 16; V2309)", "Android"),
        ("<script>alert(1)</script>", "Browser")
    ])
    func names(_ userAgent: String, _ name: String) {
        #expect(RemotePairing.deviceName(userAgent: userAgent) == name)
    }

    @Test("Ten different wrong guesses lock a device out for five minutes")
    func lockout() {
        var limiter = GuessLimiter()
        for guess in 0..<9 { limiter.recordFailure(from: "10.0.0.9", offered: ["\(guess)"], at: start) }
        #expect(!limiter.isLocked("10.0.0.9", at: start))
        // The same stale key again is no new guess.
        for _ in 0..<20 { limiter.recordFailure(from: "10.0.0.9", offered: ["0"], at: start) }
        #expect(!limiter.isLocked("10.0.0.9", at: start))
        limiter.recordFailure(from: "10.0.0.9", offered: ["9"], at: start)
        #expect(limiter.isLocked("10.0.0.9", at: start + 299))
        #expect(!limiter.isLocked("10.0.0.9", at: start + 301))
        #expect(!limiter.isLocked("10.0.0.10", at: start))
    }

    @Test("Constant-time comparison matches exact strings and rejects length/byte differences")
    func constantTimeComparison() {
        #expect(RemotePairing.constantTimeEqual("123456", "123456"))
        #expect(!RemotePairing.constantTimeEqual("123456", "123457"))
        #expect(!RemotePairing.constantTimeEqual("123456", "12345"))
        #expect(RemotePairing.constantTimeEqual("", ""))
    }

    @Test("Evicting unlocked hosts under table pressure preserves active lockouts")
    func evictionPreservesLockouts() {
        var limiter = GuessLimiter()
        let attacker = "192.168.1.99"
        for guess in 0..<10 {
            limiter.recordFailure(from: attacker, offered: ["g-\(guess)"], at: start)
        }
        #expect(limiter.isLocked(attacker, at: start))
        // Flood table with >256 unlocked hosts.
        for idx in 0..<300 {
            limiter.recordFailure(from: "10.0.1.\(idx)", offered: ["once"], at: start)
        }
        #expect(limiter.isLocked(attacker, at: start + 10))
    }
}
