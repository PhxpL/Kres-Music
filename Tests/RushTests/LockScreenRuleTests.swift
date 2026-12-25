import Foundation
import RushCore
import Testing

@Suite("The song on the lock screen")
struct LockScreenRuleTests {
    private typealias Moment = LockScreenRule.Moment

    @Test("Covers the lock screen while music plays, and not when nothing did")
    func showsForMusic() {
        var rule = LockScreenRule()
        #expect(rule.phase(at: Moment(isPlaying: false, sinceLock: 5)) == .hidden)
        #expect(rule.phase(at: Moment(hasSong: false, sinceLock: 5)) == .hidden)
        #expect(rule.phase(at: Moment(sinceLock: 5)) == .shown(controls: false))
        // Paused from the lock screen: the play button has to stay.
        #expect(rule.phase(at: Moment(isPlaying: false, sinceLock: 6)) == .shown(controls: true))
    }

    @Test("Any key or a click brings back the password field, and it stays while someone is there")
    func stepsAside() {
        var rule = LockScreenRule()
        #expect(rule.phase(at: Moment(sinceLock: 30, sinceKey: 0.1)) == .aside)
        #expect(rule.phase(at: Moment(sinceLock: 39, sinceKey: 9.1)) == .aside)
        // The pointer on its way to the password field.
        #expect(rule.phase(at: Moment(sinceLock: 42, sinceKey: 12.1, sinceMove: 0.2)) == .aside)
        #expect(rule.phase(at: Moment(sinceLock: 60, sinceKey: 30, sinceMove: 18)) == .shown(controls: false))
        #expect(rule.phase(at: Moment(sinceLock: 61, sinceClick: 0.1, sinceMove: 0.1)) == .aside)
    }

    @Test("Moving the pointer shows the playback buttons for a moment")
    func controls() {
        var rule = LockScreenRule()
        #expect(rule.phase(at: Moment(sinceLock: 30, sinceMove: 0.1)) == .shown(controls: true))
        #expect(rule.phase(at: Moment(sinceLock: 40, sinceMove: 10)) == .shown(controls: false))
    }

    @Test("The keys that locked the Mac do not count")
    func lockingKeys() {
        var rule = LockScreenRule()
        #expect(rule.phase(at: Moment(sinceLock: 0.2, sinceKey: 0.1, sinceMove: 0)) == .shown(controls: false))
        #expect(rule.phase(at: Moment(sinceLock: 5, sinceKey: 4.9)) == .shown(controls: false))
        #expect(rule.phase(at: Moment(sinceLock: 5, sinceKey: 1)) == .aside)
    }

    @Test("Unlocking and a Private Session hide it at once")
    func hides() {
        var rule = LockScreenRule()
        #expect(rule.phase(at: Moment(sinceLock: 5)) == .shown(controls: false))
        #expect(rule.phase(at: Moment(isPrivate: true, sinceLock: 6)) == .hidden)
        #expect(rule.phase(at: Moment(isLocked: false, sinceLock: 7)) == .hidden)
    }

    @Test("The preview also shows a paused song")
    func preview() {
        var rule = LockScreenRule(startsPaused: true)
        #expect(rule.phase(at: Moment(isPlaying: false, sinceLock: 0)) == .shown(controls: true))
    }
}
