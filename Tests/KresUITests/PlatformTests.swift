import ImageIO
import SwiftUI
import Testing
@testable import KresUI

@Suite("Pictures and colours")
struct PlatformTests {
    @Test("Buttons in the cover's colour keep readable text")
    func buttonTextStaysReadable() {
        func text(on color: Color) -> Color {
            ArtworkPalette(accent: color, secondaryAccent: color, meshColors: []).onAccent
        }
        #expect(text(on: Color(red: 1, green: 0.95, blue: 0.6)) == .black.opacity(0.86))
        #expect(text(on: RushTheme.playingAccent) == .white)
        // White on this orange is 2.8:1, which is too little even for an icon.
        #expect(text(on: Color(red: 1, green: 0.42, blue: 0.35)) == .black.opacity(0.86))
        #expect(text(on: .black) == .white)
    }

    @Test("Pictures keep their size when saved")
    func picturesKeepTheirSize() throws {
        let pixels = try #require(Self.solid(width: 64, height: 36))
        for data in [ImageFile.png(pixels), ImageFile.jpeg(pixels, quality: 0.85)] {
            let file = try #require(data)
            let source = try #require(CGImageSourceCreateWithData(file as CFData, nil))
            let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            #expect(image.width == 64 && image.height == 36)
        }
        #expect(PlatformImage.from(pixels).pixels?.width == 64)
        #expect(PlatformImage.from(pixels).size == CGSize(width: 64, height: 36))
    }

    @Test("A saved cover is in the kind of file it says it is")
    func filesHaveTheRightKind() throws {
        let pixels = try #require(Self.solid(width: 8, height: 8))
        let png = try #require(ImageFile.png(pixels))
        let jpeg = try #require(ImageFile.jpeg(pixels, quality: 0.85))
        #expect(png.starts(with: [0x89, 0x50, 0x4E, 0x47]))
        #expect(jpeg.starts(with: [0xFF, 0xD8, 0xFF]))
    }

    private static func solid(width: Int, height: Int) -> CGImage? {
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        context?.setFillColor(CGColor(srgbRed: 0.2, green: 0.5, blue: 0.8, alpha: 1))
        context?.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context?.makeImage()
    }
}
