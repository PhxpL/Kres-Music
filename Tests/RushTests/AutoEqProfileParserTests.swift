import Foundation
import Testing
@testable import RushCore

@Suite("AutoEq ParametricEQ parser")
struct AutoEqProfileParserTests {
    @Test("Parses valid AutoEq ParametricEQ text and computes headroom & 10-band gains")
    func parsesValidProfile() throws {
        let text = """
        Preamp: -4.5 dB
        Filter 1: ON LSC Fc 105 Hz Gain 3.0 dB Q 0.70
        Filter 2: ON PK Fc 1000 Hz Gain -2.0 dB Q 1.41
        Filter 3: OFF PK Fc 2000 Hz Gain 5.0 dB Q 2.00
        Filter 4: ON HSC Fc 8000 Hz Gain 2.5 dB Q 0.70
        """
        let profile = try AutoEqProfileParser.parse(text, name: "HD 650 Custom")
        #expect(profile.name == "HD 650 Custom")
        #expect(profile.preampDb == -4.5)
        #expect(profile.filters.count == 3)
        #expect(profile.headroomAttenuationDb == 4.5)

        let bands = profile.bandGains10()
        #expect(bands.count == 10)
        #expect(bands.allSatisfy { $0.isFinite && (-12.0...12.0).contains($0) })
        #expect(bands[0] > 1.5)
        #expect(bands[5] < -1.0)
        #expect(bands[8] > 1.0)
    }

    @Test("Rejects oversized, empty, or out-of-range filter inputs")
    func rejectsInvalidInputs() {
        #expect(throws: AutoEqParserError.noValidFilters) {
            try AutoEqProfileParser.parse("Preamp: -1.0 dB\n# comment only")
        }
        #expect(throws: AutoEqParserError.payloadTooLarge) {
            try AutoEqProfileParser.parse(String(repeating: "a", count: AutoEqProfileParser.maxBytes + 1))
        }
        let badFilter = "Filter 1: ON PK Fc 99999 Hz Gain 3.0 dB Q 1.0"
        #expect(throws: AutoEqParserError.invalidFilter(line: 1)) {
            try AutoEqProfileParser.parse(badFilter)
        }
        let tooManyLines = (1...70).map { "# line \($0)" }.joined(separator: "\n")
        #expect(throws: AutoEqParserError.tooManyLines) {
            try AutoEqProfileParser.parse(tooManyLines)
        }
    }
}
