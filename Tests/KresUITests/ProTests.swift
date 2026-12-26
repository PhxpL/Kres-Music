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

    @Test("Pro starts locked with opt-in trial available, and preview mode still works explicitly")
    func preview() {
        let locked = ProAccess(store: emptyStore())
        #expect(ProAccess.isSaleOpen)
        #expect(ProAccess.isTrialEnabled)
        #expect(!locked.isOpen && !locked.isPreview && locked.canStartTrial && locked.trialDaysLeft == 0)
        #expect(locked.shop != nil)

        let access = ProAccess(store: emptyStore(), isSaleOpen: false)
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

    @Test("Opt-in seven-day trial stays locked until started, counts down, and resists clock rollback")
    func trial() {
        let store = emptyStore()
        let start = Date()
        let before = ProAccess(store: store, isSaleOpen: true, isTrialEnabled: true, now: start)
        #expect(!before.isOpen && before.canStartTrial && before.trialDaysLeft == 0)
        #expect(before.startTrial(now: start))
        #expect(before.isOpen && before.trialDaysLeft == 7 && !before.canStartTrial)
        #expect(!before.startTrial(now: start))
        #expect(ProAccess(store: store, isSaleOpen: true, isTrialEnabled: true, now: start.addingTimeInterval(6.5 * 86_400)).isOpen)
        let expired = ProAccess(store: store, isSaleOpen: true, isTrialEnabled: true, now: start.addingTimeInterval(7.5 * 86_400))
        #expect(!expired.isOpen && !expired.canStartTrial)
        #expect(!ProAccess(store: store, isSaleOpen: true, isTrialEnabled: true, now: start).isOpen)
    }

    @Test("After the trial it is closed without a key, and a wrong key changes nothing")
    func sale() {
        let key = Curve25519.Signing.PrivateKey().publicKey.rawRepresentation.base64EncodedString()
        let store = emptyStore()
        let first = ProAccess(store: store, isSaleOpen: true, isTrialEnabled: true, publicKey: key)
        #expect(first.startTrial())
        let access = ProAccess(store: store, isSaleOpen: true, isTrialEnabled: true, publicKey: key, now: Date().addingTimeInterval(8 * 86_400))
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
