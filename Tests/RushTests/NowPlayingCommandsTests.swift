import Foundation
import MediaPlayer
import Testing
@testable import RushCore

@MainActor
@Suite("Now Playing remote commands", .serialized)
struct NowPlayingCommandsTests {
    @Test("Default skip interval and supported playback rates match contract")
    func testDefaultConstants() {
        #expect(NowPlayingBridge.defaultSkipInterval == 15)
        #expect(NowPlayingBridge.supportedPlaybackRates == [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
    }

    @Test("Skip interval resolver keeps positive finite intervals and falls back otherwise")
    func testResolvedSkipInterval() {
        #expect(NowPlayingBridge.resolvedSkipInterval(10) == 10)
        #expect(NowPlayingBridge.resolvedSkipInterval(15) == 15)
        #expect(NowPlayingBridge.resolvedSkipInterval(30) == 30)
        #expect(NowPlayingBridge.resolvedSkipInterval(0) == 15)
        #expect(NowPlayingBridge.resolvedSkipInterval(-5) == 15)
        #expect(NowPlayingBridge.resolvedSkipInterval(.nan) == 15)
        #expect(NowPlayingBridge.resolvedSkipInterval(.infinity) == 15)
    }

    @Test("Playback rate normalization filters invalid values, deduplicates, and sorts")
    func testNormalizedPlaybackRates() {
        let raw: [Float] = [2.0, -1.0, 0.0, .nan, .infinity, 1.0, 0.5, 1.0, 1.5]
        #expect(NowPlayingBridge.normalizedPlaybackRates(raw) == [0.5, 1.0, 1.5, 2.0])
        #expect(NowPlayingBridge.normalizedPlaybackRates([0.0, -2.0, .nan]).isEmpty)
    }

    @Test("State sync helpers update bridge state and MPRemoteCommandCenter properties")
    func testStateSyncHelpers() {
        let center = MPRemoteCommandCenter.shared()
        let prevRepeat = center.changeRepeatModeCommand.currentRepeatType
        let prevShuffle = center.changeShuffleModeCommand.currentShuffleType
        let prevLiked = center.likeCommand.isActive
        defer {
            center.changeRepeatModeCommand.currentRepeatType = prevRepeat
            center.changeShuffleModeCommand.currentShuffleType = prevShuffle
            center.likeCommand.isActive = prevLiked
        }

        let bridge = NowPlayingBridge()
        bridge.updateRepeatMode(.one)
        #expect(bridge.currentRepeatMode == .one)
        #expect(center.changeRepeatModeCommand.currentRepeatType == .one)

        bridge.updateRepeatMode(.all)
        #expect(bridge.currentRepeatMode == .all)
        #expect(center.changeRepeatModeCommand.currentRepeatType == .all)

        bridge.updateShuffleMode(.items)
        #expect(bridge.currentShuffleMode == .items)
        #expect(center.changeShuffleModeCommand.currentShuffleType == .items)

        bridge.updateLiked(true)
        #expect(bridge.isLiked)
        #expect(center.likeCommand.isActive)

        bridge.updateLiked(false)
        #expect(!bridge.isLiked)
        #expect(!center.likeCommand.isActive)
    }

    @Test("Optional commands stay disabled when handlers are nil while configuring intervals and rates")
    func testOptionalCommandsNilHandlers() {
        let center = MPRemoteCommandCenter.shared()
        let prevSkipFwdEnabled = center.skipForwardCommand.isEnabled
        let prevSkipBwdEnabled = center.skipBackwardCommand.isEnabled
        let prevSkipFwdIntervals = center.skipForwardCommand.preferredIntervals
        let prevSkipBwdIntervals = center.skipBackwardCommand.preferredIntervals
        let prevRepeatEnabled = center.changeRepeatModeCommand.isEnabled
        let prevRepeatType = center.changeRepeatModeCommand.currentRepeatType
        let prevShuffleEnabled = center.changeShuffleModeCommand.isEnabled
        let prevShuffleType = center.changeShuffleModeCommand.currentShuffleType
        let prevRateEnabled = center.changePlaybackRateCommand.isEnabled
        let prevRates = center.changePlaybackRateCommand.supportedPlaybackRates
        let prevLikeEnabled = center.likeCommand.isEnabled
        let prevLikeActive = center.likeCommand.isActive
        defer {
            center.skipForwardCommand.isEnabled = prevSkipFwdEnabled
            center.skipBackwardCommand.isEnabled = prevSkipBwdEnabled
            center.skipForwardCommand.preferredIntervals = prevSkipFwdIntervals
            center.skipBackwardCommand.preferredIntervals = prevSkipBwdIntervals
            center.changeRepeatModeCommand.isEnabled = prevRepeatEnabled
            center.changeRepeatModeCommand.currentRepeatType = prevRepeatType
            center.changeShuffleModeCommand.isEnabled = prevShuffleEnabled
            center.changeShuffleModeCommand.currentShuffleType = prevShuffleType
            center.changePlaybackRateCommand.isEnabled = prevRateEnabled
            center.changePlaybackRateCommand.supportedPlaybackRates = prevRates
            center.likeCommand.isEnabled = prevLikeEnabled
            center.likeCommand.isActive = prevLikeActive
        }

        let bridge = NowPlayingBridge()
        bridge.configureOptionalCommands(on: center)

        #expect(center.skipForwardCommand.preferredIntervals.map(\.doubleValue) == [15.0])
        #expect(center.skipBackwardCommand.preferredIntervals.map(\.doubleValue) == [15.0])
        #expect(center.changePlaybackRateCommand.supportedPlaybackRates.map(\.floatValue) == [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
        #expect(!center.skipForwardCommand.isEnabled)
        #expect(!center.skipBackwardCommand.isEnabled)
        #expect(!center.changeRepeatModeCommand.isEnabled)
        #expect(!center.changeShuffleModeCommand.isEnabled)
        #expect(!center.changePlaybackRateCommand.isEnabled)
        #expect(!center.likeCommand.isEnabled)
        #expect(center.changeRepeatModeCommand.currentRepeatType == .off)
        #expect(center.changeShuffleModeCommand.currentShuffleType == .off)
        #expect(!center.likeCommand.isActive)
    }
}
