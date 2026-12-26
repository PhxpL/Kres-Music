import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
#if os(macOS)
import AppKit
#endif

/// Keeps the picture and shares one CIContext, so typing next to it never redraws the code.
struct QRCodeView: View {
    let text: String
    var size: CGFloat = 128
    @State private var image: PlatformImage?

    private static let context = CIContext()

    var body: some View {
        // The card is there before the picture is: without a view, the task below would never start.
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white)
            if let image {
                Image(platformImage: image)
                    .interpolation(.none)
                    .resizable()
                    .padding(8)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel("QR code")
        .task(id: text) { image = Self.code(for: text) }
    }

    private static func code(for text: String) -> PlatformImage? {
        guard !text.isEmpty else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 6, y: 6)),
              let pixels = context.createCGImage(output, from: output.extent) else { return nil }
        return PlatformImage.from(pixels)
    }

    static func pngData(for text: String) -> Data? {
        #if os(macOS)
        guard !text.isEmpty else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let pixels = context.createCGImage(output, from: output.extent) else { return nil }
        return NSBitmapImageRep(cgImage: pixels).representation(using: .png, properties: [:])
        #else
        return nil
        #endif
    }
}
