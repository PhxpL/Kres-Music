import SwiftUI
import Testing
import RushCore
@testable import KresUI

struct TouchDesignTests {
    @Test("Every Mac text size has a style that grows with the phone's text size", arguments: [
        (CGFloat(9), Font.TextStyle.caption2), (10.5, .caption2), (11, .caption), (12, .footnote),
        (13, .subheadline), (14, .callout), (15, .body), (17, .body), (20, .title3), (22, .title2), (28, .title), (34, .largeTitle)
    ])
    func textStyles(size: CGFloat, style: Font.TextStyle) {
        #expect(TouchDesign.textStyle(forMacSize: size) == style)
    }

    @Test("A small button takes touches 44 points wide and high, around its middle")
    func fingerAreaGrows() {
        let area = FingerArea().path(in: CGRect(x: 0, y: 0, width: 24, height: 30)).boundingRect
        #expect(area == CGRect(x: -10, y: -7, width: 44, height: 44))
    }

    @Test("A big row keeps its own area")
    func fingerAreaStays() {
        let row = CGRect(x: 0, y: 0, width: 300, height: 60)
        #expect(FingerArea().path(in: row).boundingRect == row)
    }

    @Test("A control goes below its name when the name would be squeezed")
    func controlGoesBelow() {
        #expect(SideOrBelow.fitsBeside(control: 63, width: 264, minimumText: 130))
        #expect(!SideOrBelow.fitsBeside(control: 220, width: 264, minimumText: 130))
        #expect(SideOrBelow.fitsBeside(control: 118, width: 264, minimumText: 130))
    }

    @Test("A song whose length is unknown shows no length", arguments: [nil, 0, -1, .nan] as [TimeInterval?])
    func unknownLength(seconds: TimeInterval?) {
        #expect(songLength(seconds) == nil)
    }

    @Test("A known length is shown")
    func knownLength() {
        #expect(songLength(243) == "4:03")
    }

    @Test("Covers are bigger only where an iPad has the room")
    func coverSizes() {
        #expect(TouchDesign.coverSide(isTouch: false, isWide: true) == 160)
        #expect(TouchDesign.coverSide(isTouch: true, isWide: false) == 160)
        #expect(TouchDesign.coverSide(isTouch: true, isWide: true) == 200)
    }

    @MainActor
    @Test("In a narrow song row the artist name is not a button of its own")
    func narrowRowArtist() {
        let artist = ArtistRef(id: "UCx", name: "Singer")
        #expect(TrackRowView.opensArtist(artist, isNarrow: false))
        #expect(!TrackRowView.opensArtist(artist, isNarrow: true))
        #expect(!TrackRowView.opensArtist(ArtistRef(name: "No page"), isNarrow: false))
        #expect(!TrackRowView.opensArtist(nil, isNarrow: false))
    }

    @MainActor
    @Test("A song row in a column has the height for a second line of the name at accessibility text sizes")
    func compactRowHeight() {
        #expect(CompactTrackRowView.height(for: .large) == 60)
        #expect(CompactTrackRowView.height(for: .xxxLarge) == 60)
        #expect(CompactTrackRowView.height(for: .accessibility1) == 78)
    }

    @MainActor
    @Test("Song rows keep their right end clear of the small player, on touch only")
    func pillRoom() {
        #expect(PlayerPill.rowRoom(isSmall: true, isTouch: true) == PlayerPill.metrics(.bottom).size.width)
        #expect(PlayerPill.rowRoom(isSmall: false, isTouch: true) == 0)
        #expect(PlayerPill.rowRoom(isSmall: true, isTouch: false) == 0)
    }
}
