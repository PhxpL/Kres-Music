import CoreGraphics
import SwiftUI
import Testing
@testable import KresUI

@Suite("Black bars inside a cover")
struct CoverBarsTests {
    /// A grey picture whose brightness is given for every pixel, counted from the top left.
    private func picture(width: Int = 400, height: Int = 400, _ brightness: (_ x: Int, _ y: Int) -> Int) throws -> CGImage {
        let pixels = (0..<height).flatMap { y in (0..<width).map { x in UInt8(brightness(x, y)) } }
        let provider = try #require(CGDataProvider(data: Data(pixels) as CFData))
        return try #require(CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        ))
    }

    private func isClose(_ value: CGFloat, _ expected: CGFloat) -> Bool { abs(value - expected) <= 0.011 }

    @Test("A bar above with a slow fade to black below, like the cover this was found on")
    func barAbove() async throws {
        let cover = try picture { _, y in y < 30 ? 8 : (y < 200 ? 150 : max(8, 150 - (y - 200) * 2)) }
        let bars = await CoverBars.find(in: cover)
        #expect(isClose(bars.top, 0.075))
        #expect(bars.bottom == 0 && bars.left == 0 && bars.right == 0)
    }

    @Test("Each side is told apart")
    func sides() async throws {
        let below = await CoverBars.find(in: try picture { _, y in y >= 360 ? 0 : 120 })
        #expect(isClose(below.bottom, 0.1) && below.top == 0)
        let beside = await CoverBars.find(in: try picture { x, _ in x < 40 || x >= 320 ? 0 : 120 })
        #expect(isClose(beside.left, 0.1) && isClose(beside.right, 0.2) && beside.top == 0)
    }

    @Test("Covers without bars keep the whole square")
    func noBars() async throws {
        #expect(await CoverBars.find(in: try picture { _, _ in 140 }) == .none)
        #expect(await CoverBars.find(in: try picture { _, _ in 0 }) == .none)
        // A title on black: it starts suddenly, but not along the whole line.
        #expect(await CoverBars.find(in: try picture { x, y in (60..<120).contains(y) && x % 40 < 20 ? 255 : 0 }) == .none)
    }

    @Test("Bars that the enlarged video preview already hides do not count")
    func videoPreview() async throws {
        let preview = try picture(width: 640, height: 480) { _, y in y < 60 || y >= 420 ? 0 : 140 }
        #expect(await CoverBars.find(in: preview, scale: 4.0 / 3.0) == .none)
        #expect(isClose(await CoverBars.find(in: preview).top, 0.125))
    }

    @Test("The picture has faded out before it reaches its bar")
    @MainActor
    func fadeStartsAtThePicture() throws {
        func strength(_ bars: CoverBars, atRow row: Int) throws -> Int {
            let renderer = ImageRenderer(content: Color.white.frame(width: 200, height: 200)
                .mask { CoverFade(size: 200, bars: bars) }.background(.black))
            let image = try #require(renderer.cgImage)
            var pixels = [UInt8](repeating: 0, count: 200 * 200)
            let context = try #require(CGContext(
                data: &pixels, width: 200, height: 200, bitsPerComponent: 8, bytesPerRow: 200,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ))
            context.draw(image, in: CGRect(x: 0, y: 0, width: 200, height: 200))
            return withExtendedLifetime(context) { Int(pixels[row * 200 + 100]) }
        }
        let bars = CoverBars(top: 0.1)
        // Row 20 is where the picture starts: hidden now, plainly visible before.
        #expect(try strength(.none, atRow: 20) > 120)
        #expect(try strength(bars, atRow: 20) < 40)
        #expect(try strength(bars, atRow: 100) > 240)
        #expect(try strength(bars, atRow: 175) > 120)
    }
}
