import Foundation
import Testing
@testable import RushCore

@Suite("Headphone correction profiles")
struct HeadphoneCorrectionTests {
    @Test("Reference frequency bands are 10 positive finite ascending frequencies")
    func testFrequencyBands() {
        let frequencies = HeadphoneCorrection.frequencies
        #expect(frequencies.count == 10)
        #expect(frequencies.allSatisfy { $0.isFinite && $0 > 0 })
        #expect(zip(frequencies, frequencies.dropFirst()).allSatisfy { $0 < $1 })
        #expect(HeadphoneCorrection.q.isFinite && HeadphoneCorrection.q > 0)
    }

    @Test("Every profile has 10 finite gains, metadata, and a unique name")
    func testAllProfilesAreWellFormed() {
        let profiles = HeadphoneCorrection.all
        #expect(!profiles.isEmpty)

        let names = Set(profiles.map(\.name))
        #expect(names.count == profiles.count)

        for profile in profiles {
            #expect(!profile.name.isEmpty)
            #expect(!profile.source.isEmpty)
            #expect(profile.id == profile.name)
            #expect(profile.gains.count == HeadphoneCorrection.frequencies.count)
            #expect(profile.gains.allSatisfy { $0.isFinite && (-20.0...20.0).contains($0) })
        }
    }

    @Test("Lookup returns the matching profile for every known name")
    func testNamedLookupFindsAllProfiles() throws {
        for expected in HeadphoneCorrection.all {
            let found = try #require(HeadphoneCorrection.named(expected.name))
            #expect(found == expected)
        }
    }

    @Test("Lookup returns nil for nil, empty, unknown, or wrong-case names", arguments: [
        nil as String?,
        "",
        "   ",
        "Unknown Model",
        "apple airpods max"
    ])
    func testNamedLookupMissingOrEmpty(query: String?) {
        #expect(HeadphoneCorrection.named(query) == nil)
    }

    @Test("DSP headroom stays finite for known and unknown headphone profiles")
    func testDSPHeadroomIntegration() {
        var known = AudioDSPSettings()
        known.headphones = "Sony WH-1000XM5"
        #expect(known.isAnyProcessingActive)
        let knownDb = known.computedHeadroomAttenuationDb(sampleRate: 48_000)
        #expect(knownDb.isFinite)
        #expect(knownDb <= 0.0)

        var empty = AudioDSPSettings()
        empty.headphones = ""
        #expect(empty.computedHeadroomAttenuationDb(sampleRate: 48_000) == 0.0)

        var unknown = AudioDSPSettings()
        unknown.headphones = "Does Not Exist"
        #expect(unknown.computedHeadroomAttenuationDb(sampleRate: 48_000) == 0.0)
    }
}
