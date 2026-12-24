import CoreGraphics
import Foundation
import Testing
@testable import KresUI

struct LetterboxTests {
    private let video = URL(string: "https://i.ytimg.com/vi/abc123/sddefault.jpg")

    @Test func fourByThreePreviewIsEnlargedPastItsBars() {
        #expect(ArtworkImage.letterboxScale(url: video, imageSize: CGSize(width: 640, height: 480)) == CGFloat(4.0 / 3.0))
    }

    @Test func otherPicturesAreNot() {
        #expect(ArtworkImage.letterboxScale(url: video, imageSize: CGSize(width: 1280, height: 720)) == 1)
        let cover = URL(string: "https://lh3.googleusercontent.com/a=w600-h600")
        #expect(ArtworkImage.letterboxScale(url: cover, imageSize: CGSize(width: 640, height: 480)) == 1)
    }
}
