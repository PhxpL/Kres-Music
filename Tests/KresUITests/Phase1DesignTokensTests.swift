import Foundation
import SwiftUI
import Testing
@testable import KresUI

@Suite("Phase 1 Design Tokens (UIDensity, KresType, KresSurface)")
struct Phase1DesignTokensTests {
    // MARK: - UIDensity

    @Test("UIDensity defines crate, studio, and lounge with monotonic spacing")
    func uiDensityMonotonicSpacing() {
        #expect(UIDensity.allCases == [.crate, .studio, .lounge])

        #expect(UIDensity.crate.rowVerticalPadding == 6)
        #expect(UIDensity.studio.rowVerticalPadding == 9)
        #expect(UIDensity.lounge.rowVerticalPadding == 12)

        #expect(UIDensity.crate.sectionSpacing == 20)
        #expect(UIDensity.studio.sectionSpacing == 28)
        #expect(UIDensity.lounge.sectionSpacing == 36)

        #expect(UIDensity.crate.cardGap == 10)
        #expect(UIDensity.studio.cardGap == 14)
        #expect(UIDensity.lounge.cardGap == 18)

        #expect(UIDensity.crate.listHorizontalPadding == 12)
        #expect(UIDensity.studio.listHorizontalPadding == 16)
        #expect(UIDensity.lounge.listHorizontalPadding == 20)

        let densities: [UIDensity] = [.crate, .studio, .lounge]
        for pair in zip(densities, densities.dropFirst()) {
            #expect(pair.0.rowVerticalPadding < pair.1.rowVerticalPadding)
            #expect(pair.0.sectionSpacing < pair.1.sectionSpacing)
            #expect(pair.0.cardGap < pair.1.cardGap)
            #expect(pair.0.listHorizontalPadding < pair.1.listHorizontalPadding)
        }
    }

    @Test("UIDensity exposes stable ids, titles, and studio environment default")
    func uiDensityMetadataAndDefault() {
        #expect(UIDensity.crate.id == "crate")
        #expect(UIDensity.studio.id == "studio")
        #expect(UIDensity.lounge.id == "lounge")

        #expect(UIDensity.crate.title == "Crate (Compact)")
        #expect(UIDensity.studio.title == "Studio (Default)")
        #expect(UIDensity.lounge.title == "Lounge (Comfortable)")

        let env = EnvironmentValues()
        #expect(env.uiDensity == .studio)
    }

    @Test("UIDensity.loadInitial defaults to studio and restores valid persisted values")
    func uiDensityPersistence() throws {
        let suiteName = "Phase1DesignTokensTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        #expect(UIDensity.loadInitial(from: defaults) == .studio)

        defaults.set(UIDensity.crate.rawValue, forKey: UIDensity.storageKey)
        #expect(UIDensity.loadInitial(from: defaults) == .crate)

        defaults.set(UIDensity.lounge.rawValue, forKey: UIDensity.storageKey)
        #expect(UIDensity.loadInitial(from: defaults) == .lounge)

        defaults.set("unknown-density", forKey: UIDensity.storageKey)
        #expect(UIDensity.loadInitial(from: defaults) == .studio)
    }

    // MARK: - KresType

    @Test("KresType defines the canonical 7-step typography scale with 11pt floor")
    func kresTypeCanonicalScale() {
        #expect(KresType.allCases.count == 7)
        #expect(KresType.allCases == [.micro, .caption, .body, .subhead, .title3, .title2, .title1])

        let sizes = KresType.allCases.map(\.size)
        #expect(sizes == [11, 12, 13, 15, 17, 22, 26])
        #expect(sizes.first == 11)

        for pair in zip(sizes, sizes.dropFirst()) {
            #expect(pair.0 < pair.1)
        }
    }

    @Test("KresType default weights avoid thin/light weights and Font.kres resolves cleanly")
    func kresTypeWeightsAndFonts() {
        #expect(KresType.micro.defaultWeight == .medium)
        #expect(KresType.caption.defaultWeight == .regular)
        #expect(KresType.body.defaultWeight == .regular)
        #expect(KresType.subhead.defaultWeight == .semibold)
        #expect(KresType.title3.defaultWeight == .semibold)
        #expect(KresType.title2.defaultWeight == .bold)
        #expect(KresType.title1.defaultWeight == .bold)

        for style in KresType.allCases {
            let defaultFont = Font.kres(style)
            let explicitFont = Font.kres(style, weight: style.defaultWeight)
            #expect(defaultFont == explicitFont)
        }
    }

    // MARK: - KresSurface

    @Test("KresSurface content fills are fully opaque and step up in luminance")
    func kresSurfaceOpaqueTokens() {
        let env = EnvironmentValues()
        let opaqueTiers: [Color] = [
            KresSurface.canvas,
            KresSurface.card,
            KresSurface.elevated,
            KresSurface.hover,
            KresSurface.selected,
        ]

        let resolved = opaqueTiers.map { $0.resolve(in: env) }
        for color in resolved {
            #expect(color.opacity >= 0.999)
        }

        let luminances = opaqueTiers.map { ArtworkPalette.luminance(of: $0) }
        for pair in zip(luminances, luminances.dropFirst()) {
            #expect(pair.0 < pair.1)
        }

        let stroke = KresSurface.stroke.resolve(in: env)
        let strokeStrong = KresSurface.strokeStrong.resolve(in: env)
        #expect(stroke.opacity > 0 && stroke.opacity < 1)
        #expect(strokeStrong.opacity > stroke.opacity && strokeStrong.opacity < 1)
    }
}
