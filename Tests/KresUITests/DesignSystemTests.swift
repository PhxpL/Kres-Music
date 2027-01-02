import SwiftUI
import Testing
@testable import KresUI

@MainActor
@Suite("Design System Tokens & Contrast")
struct DesignSystemTests {
    @Test("snappedFontSize clamps to 11pt floor and snaps UI sizes to integer steps")
    func typographyScaleSnapping() {
        #expect(RushTheme.snappedFontSize(9) == 11)
        #expect(RushTheme.snappedFontSize(10) == 11)
        #expect(RushTheme.snappedFontSize(10.5) == 11)
        #expect(RushTheme.snappedFontSize(11.5) == 12)
        #expect(RushTheme.snappedFontSize(12.5) == 13)
        #expect(RushTheme.snappedFontSize(13.5) == 13)
        #expect(RushTheme.snappedFontSize(14.5) == 15)
        #expect(RushTheme.snappedFontSize(16) == 17)
        #expect(RushTheme.snappedFontSize(18) == 17)
        #expect(RushTheme.snappedFontSize(22) == 20)
        #expect(RushTheme.snappedFontSize(28) == 28)
        // Oversized display numerals stay untouched.
        #expect(RushTheme.snappedFontSize(48) == 48)
    }

    @Test("Hero card radius and padding resolve to concentric 8pt inner badge radius")
    func concentricHeroCardTokens() {
        #expect(RushTheme.heroCardRadius - RushTheme.heroCardPadding == RushTheme.radiusSM)
        #expect(RushTheme.heroCardRadius == 20)
        #expect(RushTheme.heroCardPadding == 12)
        #expect(RushTheme.cardRadius == 12)
    }

    @Test("ArtworkPalette contrast enforcement guarantees readable 4.5:1 and 6:1 floors")
    func contrastEnforcement() {
        let darkBg = RushTheme.baseBackground
        let dimGray = Color(red: 0.25, green: 0.25, blue: 0.27)
        #expect(ArtworkPalette.contrastRatio(dimGray, darkBg) < 4.5)

        let fixedSecondary = ArtworkPalette.ensuringContrast(dimGray, on: darkBg, minimumRatio: 4.5)
        #expect(ArtworkPalette.contrastRatio(fixedSecondary, darkBg) >= 4.49)

        let fixedPrimary = ArtworkPalette.ensuringContrast(dimGray, on: darkBg, minimumRatio: 6.0)
        #expect(ArtworkPalette.contrastRatio(fixedPrimary, darkBg) >= 5.99)

        let whiteOnBlack = ArtworkPalette.contrastRatio(.white, .black)
        #expect(whiteOnBlack > 20.9)
    }

    @Test("resolvedAccent increases luminance separation when Increase Contrast is enabled")
    func resolvedAccentIncreaseContrast() {
        let base = RushTheme.playingAccent
        let standard = RushTheme.resolvedAccent(base, colorScheme: .dark, contrast: .standard)
        let increased = RushTheme.resolvedAccent(base, colorScheme: .dark, contrast: .increased)
        #expect(ArtworkPalette.luminance(of: increased) > ArtworkPalette.luminance(of: standard))

        let lightIncreased = RushTheme.resolvedAccent(base, colorScheme: .light, contrast: .increased)
        #expect(ArtworkPalette.luminance(of: lightIncreased) < ArtworkPalette.luminance(of: standard))
    }

    @Test("StationPresentation strips noisy boilerplate suffixes while preserving tour names")
    func stationDisplayTitleCleanup() {
        #expect(
            StationPresentation.displayTitle(
                for: "The Cranberries TV | Official YouTube Station",
                artist: "TheCranberriesTV"
            ) == "The Cranberries TV"
        )
        #expect(
            StationPresentation.displayTitle(
                for: "Oasis - The Station",
                artist: "Oasis"
            ) == "Oasis"
        )
        #expect(
            StationPresentation.displayTitle(
                for: "Joji - SOLARIS TOUR Station",
                artist: "Joji"
            ) == "Joji - SOLARIS TOUR Station"
        )
        #expect(
            StationPresentation.displayTitle(
                for: " | Official YouTube Station",
                artist: "Unknown"
            ) == "| Official YouTube Station"
        )
    }
}
