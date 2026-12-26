import CoreGraphics
import SwiftUI

/// Black bars that are part of a cover's own picture, as shares of the square it is shown in.
/// A bar only counts when the picture starts behind it with a hard line. Artwork that darkens
/// slowly towards its edge has none.
struct CoverBars: Equatable, Sendable {
    var top: CGFloat = 0
    var bottom: CGFloat = 0
    var left: CGFloat = 0
    var right: CGFloat = 0

    static let none = CoverBars()

    /// Reads the picture the way `ArtworkImage` shows it: filling a square, `scale` times larger.
    @concurrent
    static func find(in picture: CGImage, scale: CGFloat = 1) async -> CoverBars {
        let side = 200
        var grey = [UInt8](repeating: 0, count: side * side)
        let drawn = grey.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(
                data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            let width = CGFloat(picture.width), height = CGFloat(picture.height)
            let fill = CGFloat(side) / min(width, height) * scale
            let size = CGSize(width: width * fill, height: height * fill)
            context.interpolationQuality = .medium
            context.draw(picture, in: CGRect(
                x: (CGFloat(side) - size.width) / 2, y: (CGFloat(side) - size.height) / 2,
                width: size.width, height: size.height
            ))
            return true
        }
        guard drawn else { return .none }

        func bar(_ pixel: (_ line: Int, _ position: Int) -> Int) -> CGFloat {
            CGFloat(barLength(side: side) { line in (0..<side).map { Int(grey[pixel(line, $0)]) } }) / CGFloat(side)
        }
        return CoverBars(
            top: bar { $0 * side + $1 },
            bottom: bar { (side - 1 - $0) * side + $1 },
            left: bar { $1 * side + $0 },
            right: bar { $1 * side + side - 1 - $0 }
        )
    }

    /// How many lines, counted from one edge, are a black bar.
    private static func barLength(side: Int, line: (Int) -> [Int]) -> Int {
        let black = 24
        let longest = side * 35 / 100
        var length = 0
        while length <= longest, line(length).allSatisfy({ $0 <= black }) { length += 1 }
        guard length > 0, length <= longest else { return 0 }
        // The line at the border can be a mix of both, so look just behind it. A title on black also
        // starts suddenly, but it leaves gaps: the picture must be there along most of the line.
        let behind = line(length + 1)
        let lit = behind.count { $0 > black + 16 }
        return lit * 4 >= side * 3 ? length : 0
    }
}

/// The shape a large cover is seen through. It has no edge: the picture fades into the colors behind
/// it, starting where the picture itself starts and not at the bars around it.
struct CoverFade: View {
    let size: CGFloat
    var bars = CoverBars.none

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.14, style: .continuous)
            .padding(EdgeInsets(
                top: size * (0.08 + bars.top), leading: size * (0.08 + bars.left),
                bottom: size * (0.08 + bars.bottom), trailing: size * (0.08 + bars.right)
            ))
            .frame(width: size, height: size)
            .blur(radius: size * 0.04)
            // Left and right are those of the picture, in every language.
            .environment(\.layoutDirection, .leftToRight)
    }
}
