import AVFoundation
import CoreGraphics
import Foundation

/// Writes drawn frames to an MP4 without sound, for people to add the song where they post it.
@MainActor
public final class SilentVideoWriter {
    public enum Failure: Error { case cannotWrite }

    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    private let frames: AVAssetWriterInputPixelBufferAdaptor
    private let size: CGSize
    private let framesPerSecond: Int32
    private var frame: Int64 = 0

    /// `size` must be even in both directions, as H.264 requires.
    public init(url: URL, size: CGSize, framesPerSecond: Int32) throws {
        self.size = size
        self.framesPerSecond = framesPerSecond
        writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height),
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
            ]
        ])
        input.expectsMediaDataInRealTime = false
        frames = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(size.width),
            kCVPixelBufferHeightKey as String: Int(size.height)
        ])
        guard writer.canAdd(input) else { throw Failure.cannotWrite }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? Failure.cannotWrite }
        writer.startSession(atSourceTime: .zero)
    }

    /// Adds one frame. The context has CoreGraphics' own direction, with the origin at the bottom.
    public func append(_ draw: (CGContext) -> Void) async throws {
        while !input.isReadyForMoreMediaData {
            guard writer.status == .writing else { throw writer.error ?? Failure.cannotWrite }
            try await Task.sleep(for: .milliseconds(2))
        }
        var buffer: CVPixelBuffer?
        guard let pool = frames.pixelBufferPool,
              CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess,
              let buffer else { throw writer.error ?? Failure.cannotWrite }

        CVPixelBufferLockBaseAddress(buffer, [])
        let context = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer),
            width: Int(size.width), height: Int(size.height),
            bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        )
        if let context { draw(context) }
        CVPixelBufferUnlockBaseAddress(buffer, [])

        let time = CMTime(value: frame, timescale: framesPerSecond)
        guard context != nil, frames.append(buffer, withPresentationTime: time) else {
            throw writer.error ?? Failure.cannotWrite
        }
        frame += 1
    }

    public func finish() async throws {
        writer.endSession(atSourceTime: CMTime(value: frame, timescale: framesPerSecond))
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? Failure.cannotWrite }
    }

    public func cancel() {
        writer.cancelWriting()
    }
}
