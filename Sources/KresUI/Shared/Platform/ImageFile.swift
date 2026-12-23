import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Turns pixels into the contents of a picture file.
enum ImageFile {
    static func png(_ pixels: CGImage) -> Data? {
        encode(pixels, as: .png)
    }

    static func jpeg(_ pixels: CGImage, quality: Double) -> Data? {
        encode(pixels, as: .jpeg, options: [kCGImageDestinationLossyCompressionQuality: quality])
    }

    private static func encode(_ pixels: CGImage, as type: UTType, options: [CFString: Any] = [:]) -> Data? {
        let data = NSMutableData()
        guard let file = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(file, pixels, options as CFDictionary)
        return CGImageDestinationFinalize(file) ? data as Data : nil
    }
}
