import CryptoKit
import Foundation
import RushCore
import Testing
@testable import KresUI

@MainActor
@Suite("KresMusic Pro")
struct ProTests {
    private func emptyStore() -> UserDefaults {
        let name = "ProTests.\(UUID().uuidString)"
        let store = UserDefaults(suiteName: name)!
        store.removePersistentDomain(forName: name)
        return store
    }

    @Test("Everything is open while there is no sale, and nobody is sent to the test shop")
    func preview() {
        let access = ProAccess(store: emptyStore())
        #expect(!ProAccess.isSaleOpen)
        #expect(access.isOpen && access.isPreview)
        #expect(access.shop == nil)
    }

    @Test("The sale can't start with Stripe's test page")
    func saleIsReady() {
        guard ProAccess.isSaleOpen else { return }
        #expect(ProAccess.shop?.path().hasPrefix("/test_") == false)
    }

    @Test("The public key can check keys")
    func publicKey() throws {
        let data = try #require(Data(base64Encoded: ProAccess.publicKey))
        #expect(throws: Never.self) { try Curve25519.Signing.PublicKey(rawRepresentation: data) }
    }

    @Test("The sale starts with a trial of seven days, which no other day before it uses up")
    func trial() {
        let store = emptyStore()
        let start = Date()
        #expect(ProAccess(store: store, now: start.addingTimeInterval(-30 * 86_400)).trialDaysLeft == 0)
        let first = ProAccess(store: store, isSaleOpen: true, now: start)
        #expect(first.isOpen && first.trialDaysLeft == 7)
        #expect(ProAccess(store: store, isSaleOpen: true, now: start.addingTimeInterval(6.5 * 86_400)).isOpen)
        #expect(!ProAccess(store: store, isSaleOpen: true, now: start.addingTimeInterval(7.5 * 86_400)).isOpen)
        #expect(!ProAccess(store: store, isSaleOpen: true, now: start).isOpen)
    }

    @Test("After the trial it is closed without a key, and a wrong key changes nothing")
    func sale() {
        let key = Curve25519.Signing.PrivateKey().publicKey.rawRepresentation.base64EncodedString()
        let store = emptyStore()
        _ = ProAccess(store: store, isSaleOpen: true, publicKey: key)
        let access = ProAccess(store: store, isSaleOpen: true, publicKey: key, now: Date().addingTimeInterval(8 * 86_400))
        #expect(!access.isOpen)
        #expect(!access.unlock(with: "KRES-nothing"))
        #expect(!access.isOpen)
        #expect(access.shop != nil)
    }

    @Test("Without Pro the app looks as it always did, and the choices wait")
    func choicesWait() {
        let store = emptyStore()
        let open = ProSettings(store: store)
        #expect(open.visualizer == .off && open.coverStyle == .cover && !open.isPetVisible && !open.trackpadBass)
        #expect(!open.movesWithSound)
        open.visualizer = .waves
        #expect(open.movesWithSound)
        open.petSkin = .robot
        #expect(ProSettings(store: store, isOpen: false).visualizer == .off)
        #expect(ProSettings(store: store).visualizer == .waves)
        #expect(ProSettings(store: store).petSkin == .robot)
    }
}
