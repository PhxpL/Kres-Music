import Foundation
import Testing
@testable import KresUI

@Suite("Phase 1 UX Polish")
struct Phase1UXTests {
    @Test("PlayerTimeDisplayMode cycles total -> remaining -> endTime -> total")
    func timeModeCycling() {
        #expect(PlayerTimeDisplayMode.total.next == .remaining)
        #expect(PlayerTimeDisplayMode.remaining.next == .endTime)
        #expect(PlayerTimeDisplayMode.endTime.next == .total)
    }

    @Test("PlayerTimeDisplayMode formats total, remaining, and wall-clock end time with playback rate")
    func timeFormatting() {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        #expect(PlayerTimeDisplayMode.formatted(mode: .total, position: 60, duration: 240, now: base) == "4:00")
        #expect(PlayerTimeDisplayMode.formatted(mode: .remaining, position: 60, duration: 240, now: base) == "-3:00")
        #expect(PlayerTimeDisplayMode.formatted(mode: .total, position: 0, duration: 0, now: base) == "--:--")

        // 180s remaining at 2.0x speed = 90s wall-clock
        let end2x = PlayerTimeDisplayMode.formatted(
            mode: .endTime,
            position: 60,
            duration: 240,
            playbackRate: 2.0,
            now: base,
            endTimeFormatter: { date in
                let delta = Int(date.timeIntervalSince(base).rounded())
                return "+\(delta)s"
            }
        )
        #expect(end2x.contains("+90s"))
    }

    @Test("SetupFlowStore persists and resumes mid-setup across instances")
    @MainActor
    func setupFlowResumes() {
        let suiteName = "kres.test.setup.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let first = SetupFlowStore(defaults: defaults)
        first.begin()
        first.advance() // account
        first.advance() // surfaces
        first.suspend() // user closes app mid-setup

        let reopened = SetupFlowStore(defaults: defaults)
        #expect(reopened.currentStep == .surfaces)
        #expect(reopened.isInProgress == true)
        #expect(reopened.isCompleted == false)

        reopened.resumeIfNeeded()
        #expect(reopened.isPresented == true)

        reopened.advance() // shortcuts
        reopened.advance() // done -> finish
        #expect(reopened.isCompleted == true)
        #expect(reopened.isPresented == false)

        let afterDone = SetupFlowStore(defaults: defaults)
        afterDone.resumeIfNeeded()
        #expect(afterDone.isPresented == false)
    }
}
