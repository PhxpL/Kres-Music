import Foundation
import Testing
@testable import RushCore

@Suite("Smart Mix & Late-Night Mode")
struct SmartMixAndNightModeTests {
    @Test("Smart Mix yields to gapless playback for consecutive same-album tracks")
    func testSmartMixRespectsAlbumContinuity() {
        let plan = SmartTransitionPlanner.plan(
            configuredCrossfadeSeconds: 8.0,
            smartMixEnabled: true,
            currentDuration: 210.0,
            currentLyrics: nil,
            nextLyrics: nil,
            isSameAlbumSequential: true
        )
        #expect(plan.reason == .sameAlbumGapless)
        #expect(plan.crossfadeSeconds == 0.0)
    }

    @Test("Smart Mix places crossfade inside vocal-free outro and intro windows")
    func testSmartMixUsesVocalFreeWindows() {
        let currentDoc = LyricDocument(
            source: .lrclib,
            lines: [LyricLine(id: 0, startMs: 170_000, endMs: 195_000, text: "Final chorus")],
            isSynced: true
        )
        let nextDoc = LyricDocument(
            source: .lrclib,
            lines: [LyricLine(id: 0, startMs: 4_200, endMs: 8_000, text: "Opening line")],
            isSynced: true
        )
        let plan = SmartTransitionPlanner.plan(
            configuredCrossfadeSeconds: 10.0,
            smartMixEnabled: true,
            currentDuration: 205.0,
            currentLyrics: currentDoc,
            nextLyrics: nextDoc,
            isSameAlbumSequential: false
        )
        #expect(plan.reason == .lyricOutroIntro)
        // Outro window = 205 - 195 = 10s; Intro window = 4.2s -> min is 4.2s
        #expect(abs(plan.crossfadeSeconds - 4.2) < 0.05)
    }

    @Test("Late-Night Mode lifts quiet signals and limits loud peaks below -0.5 dBFS")
    func testNightModeCompressionAndLimiting() throws {
        var settings = AudioDSPSettings()
        #expect(!settings.isAnyProcessingActive)
        settings.nightMode = .lateNight
        #expect(settings.isAnyProcessingActive)

        let encoded = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AudioDSPSettings.self, from: encoded)
        #expect(decoded.nightMode == .lateNight)

        var drc = NightModeDynamics()
        let frames = 2048
        var left = [Float](repeating: 0.05, count: frames)
        var right = [Float](repeating: 0.05, count: frames)
        drc.process(left: &left, right: &right, frames: frames, preset: .lateNight, sampleRate: 48_000)
        // Quiet signal (-26 dBFS) should receive makeup lift
        #expect(left[frames - 1] > 0.08)

        // Loud signal (+6 dBFS) should be compressed & brickwall limited <= -0.5 dBFS
        var hotL = [Float](repeating: 2.0, count: frames)
        var hotR = [Float](repeating: -2.0, count: frames)
        drc.process(left: &hotL, right: &hotR, frames: frames, preset: .lateNight, sampleRate: 48_000)
        let maxAbs = max(abs(hotL[frames - 1]), abs(hotR[frames - 1]))
        #expect(maxAbs <= NightModeDynamics.ceilingLinear + 0.0001)
    }

    @Test("Older AudioDSPSettings JSON without nightMode decodes safely as .off")
    func testLegacyAudioDSPSettingsDecodeDefaultOff() throws {
        let legacyJSON = Data("""
        {
          "isEQEnabled": false,
          "preset": "Flat",
          "bandGains": [0,0,0,0,0,0,0,0,0,0],
          "vibrantBass": 0,
          "autoHeadroomComp": true,
          "isSpatialEnabled": false,
          "spatialPreset": "Studio"
        }
        """.utf8)
        let decoded = try JSONDecoder().decode(AudioDSPSettings.self, from: legacyJSON)
        #expect(decoded.nightMode == .off)
        #expect(!decoded.isAnyProcessingActive)
    }

    @Test("NightModePreset.off leaves audio samples untouched")
    func testNightModeOffIsPassthrough() {
        var drc = NightModeDynamics()
        var left: [Float] = [0.1, -0.5, 0.9, 1.2]
        var right: [Float] = [-0.2, 0.4, -0.8, -1.1]
        let origL = left
        let origR = right
        drc.process(left: &left, right: &right, frames: left.count, preset: .off, sampleRate: 48_000)
        #expect(left == origL)
        #expect(right == origR)
    }

    @Test("Late-Night Mode handles mono buffers (right: nil) and limits peaks")
    func testNightModeMonoLiftAndLimit() {
        var drc = NightModeDynamics()
        let frames = 2048
        var quiet = [Float](repeating: 0.05, count: frames)
        drc.process(left: &quiet, right: nil, frames: frames, preset: .lateNight, sampleRate: 48_000)
        #expect(quiet[frames - 1] > 0.08)

        var hot = [Float](repeating: 2.0, count: frames)
        drc.process(left: &hot, right: nil, frames: frames, preset: .lateNight, sampleRate: 48_000)
        #expect(abs(hot[frames - 1]) <= NightModeDynamics.ceilingLinear + 0.0001)
    }
}
