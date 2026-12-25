import Foundation
import Testing
@testable import RushCore

@Suite("The desktop pet")
struct PetBrainTests {
    private struct Dice: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var value = (state ^ (state >> 30)) &* 0xBF58_476D_1CE4_E5B9
            value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
            return value ^ (value >> 31)
        }
    }

    private func live(_ brain: inout PetBrain, from start: Double, seconds: Double, isPlaying: Bool,
                      room: (Double, Double) = (400, 400), seed: UInt64 = 7) -> [PetBrain.Mood] {
        var dice = Dice(state: seed)
        return stride(from: start, to: start + seconds, by: 0.1).map { now in
            brain.think(now: now, isPlaying: isPlaying, room: (left: room.0, right: room.1), using: &dice)
            return brain.mood
        }
    }

    @Test("Dances while music plays and sits down after it")
    func dances() {
        var brain = PetBrain(now: 0)
        #expect(live(&brain, from: 0, seconds: 20, isPlaying: true).allSatisfy { $0 == .dancing })
        #expect(live(&brain, from: 20, seconds: 1, isPlaying: false).last == .sitting)
    }

    @Test("Falls asleep when it is quiet for long, and music or a click wakes it")
    func sleeps() {
        var brain = PetBrain(now: 0)
        #expect(live(&brain, from: 0, seconds: 200, isPlaying: false).last == .sleeping)
        var other = brain
        #expect(live(&brain, from: 200, seconds: 1, isPlaying: true).last == .dancing)
        other.poke(now: 200)
        #expect(other.mood == .happy)
        #expect(live(&other, from: 200, seconds: 2, isPlaying: false).last == .sitting)
    }

    @Test("Never walks into the edge of the screen", arguments: 1...20)
    func edges(seed: UInt64) {
        var brain = PetBrain(now: 0)
        let moods = live(&brain, from: 0, seconds: 80, isPlaying: false, room: (0, 300), seed: seed)
        #expect(!moods.contains(.walking(direction: -1)))
        var boxed = PetBrain(now: 0)
        let still = live(&boxed, from: 0, seconds: 80, isPlaying: false, room: (10, 10), seed: seed)
        #expect(!still.contains { if case .walking = $0 { true } else { false } })
    }

    @Test("With less motion it does not move at all")
    func still() {
        let a = PetPose.pose(mood: .dancing, since: 0, now: 1, beat: 1, beatCount: 1, isStill: true)
        let b = PetPose.pose(mood: .dancing, since: 0, now: 9, beat: 0, beatCount: 2, isStill: true)
        #expect(a == b)
    }

    @Test("Every pet has a drawing of its own that stays within its box", arguments: PetSkin.allCases)
    func drawings(skin: PetSkin) {
        let shapes = PetDrawing.shapes(skin, pose: PetPose())
        #expect(shapes.contains { $0.paint == .accent })
        for case .ellipse(let x, let y, let width, let height) in shapes.flatMap(\.steps) {
            #expect(x >= 0 && y >= -0.03 && x + width <= 1 && y + height <= 1.01)
        }
        #expect(PetSkin.allCases.filter { PetDrawing.shapes($0, pose: PetPose()) == shapes } == [skin])
    }

    @Test("A beat moves the pet part of the way at once, and all the way soon after")
    func eases() {
        var target = PetPose()
        target.lean = 10
        target.squash = 0.1
        let first = target.eased(from: PetPose(), elapsed: 1.0 / 60)
        #expect(first.lean > 0 && first.lean < 5)
        #expect(first.squash > 0 && first.squash < 0.05)
        #expect(target.eased(from: PetPose(), elapsed: 0.5).lean > 9.9)
    }

    @Test("A hiding Dock comes out at the edge of the screen and stays while the pointer is on it")
    func hidingDock() {
        var dock = HidingDock()
        #expect(dock.reach(pointer: 40, height: 76) == 0)
        #expect(dock.reach(pointer: 0, height: 76) == 76)
        #expect(dock.reach(pointer: 60, height: 76) == 76)
        #expect(dock.reach(pointer: 120, height: 76) == 0)
        #expect(dock.reach(pointer: .infinity, height: 76) == 0)
    }
}
