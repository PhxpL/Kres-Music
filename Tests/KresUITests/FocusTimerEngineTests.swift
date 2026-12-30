import Testing
@testable import KresUI

@MainActor
@Suite("FocusTimerEngine")
struct FocusTimerEngineTests {
    @Test("Preset changes reset remaining seconds when paused")
    func presetUpdatesRemaining() {
        let timer = FocusTimerEngine()
        #expect(timer.phase == .focus)
        #expect(timer.remainingSeconds == 25 * 60)
        #expect(timer.formattedRemaining == "25:00")

        timer.preset = .deep
        #expect(timer.remainingSeconds == 50 * 60)
        #expect(timer.formattedRemaining == "50:00")

        timer.preset = .short
        #expect(timer.remainingSeconds == 15 * 60)
    }

    @Test("skipPhase cycles Focus -> Break -> Focus and counts completed sessions")
    func phaseCycling() {
        let timer = FocusTimerEngine()
        timer.preset = .short
        timer.skipPhase()
        #expect(timer.phase == .rest)
        #expect(timer.completedSessions == 1)
        #expect(timer.remainingSeconds == 3 * 60)

        timer.skipPhase()
        #expect(timer.phase == .focus)
        #expect(timer.completedSessions == 1)
        #expect(timer.remainingSeconds == 15 * 60)

        timer.reset()
        #expect(!timer.isRunning)
        #expect(timer.phase == .focus)
    }
}
