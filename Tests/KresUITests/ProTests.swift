import Foundation
import RushCore
import Testing
@testable import KresUI

@MainActor
@Suite("KresMusic extra features")
struct ProTests {
    private func emptyStore() -> UserDefaults {
        let name = "ProTests.\(UUID().uuidString)"
        let store = UserDefaults(suiteName: name)!
        store.removePersistentDomain(forName: name)
        return store
    }

    @Test("All extra features are open by default")
    func openByDefault() {
        let access = ProAccess()
        #expect(access.isOpen)
    }

    @Test("Extra feature choices persist and track sound reactivity")
    func choicesPersist() {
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
