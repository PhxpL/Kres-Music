import AVFoundation
import CoreMedia
import Foundation

/// How KresMusic handles native Apple Spatial Audio and Dolby Atmos multichannel tracks.
public enum DolbyAtmosMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case automatic = "Automatic"
    case alwaysOn = "Always On"
    case off = "Off"

    public var id: String { rawValue }

    /// Native AVFoundation spatialization formats applied to each `AVPlayerItem`.
    public var spatializationFormats: AVAudioSpatializationFormats {
        switch self {
        case .automatic:
            return .multichannel
        case .alwaysOn:
            return .monoStereoAndMultichannel
        case .off:
            return []
        }
    }
}

/// Real codec and channel metadata inspected directly from the playing `AVAsset`.
public struct LiveAudioFormat: Equatable, Sendable {
    public let codecName: String
    public let channelCount: Int
    public let sampleRateHz: Double
    public let isDolbyAtmos: Bool
    public let isMultichannel: Bool
    public let isLossless: Bool
    public let isSpatialPassthrough: Bool

    public init(
        codecName: String,
        channelCount: Int,
        sampleRateHz: Double,
        isDolbyAtmos: Bool,
        isMultichannel: Bool,
        isLossless: Bool,
        isSpatialPassthrough: Bool
    ) {
        self.codecName = codecName
        self.channelCount = channelCount
        self.sampleRateHz = sampleRateHz
        self.isDolbyAtmos = isDolbyAtmos
        self.isMultichannel = isMultichannel
        self.isLossless = isLossless
        self.isSpatialPassthrough = isSpatialPassthrough
    }

    public var channelLabel: String {
        if isDolbyAtmos { return "Dolby Atmos" }
        if channelCount >= 8 { return "7.1 Surround" }
        if channelCount >= 6 { return "5.1 Surround" }
        if channelCount > 2 { return "\(channelCount)ch Surround" }
        if channelCount == 2 { return "Stereo" }
        if channelCount == 1 { return "Mono" }
        return "Stereo"
    }

    public func withSpatialPassthrough(_ enabled: Bool) -> LiveAudioFormat {
        LiveAudioFormat(
            codecName: codecName,
            channelCount: channelCount,
            sampleRateHz: sampleRateHz,
            isDolbyAtmos: isDolbyAtmos,
            isMultichannel: isMultichannel,
            isLossless: isLossless,
            isSpatialPassthrough: enabled
        )
    }

    public static func from(
        formatSubType: FourCharCode,
        channelCount: Int,
        sampleRateHz: Double,
        isSpatialPassthrough: Bool = false
    ) -> LiveAudioFormat {
        switch formatSubType {
        case kAudioFormatEnhancedAC3:
            return LiveAudioFormat(
                codecName: "Dolby Atmos (E-AC-3)",
                channelCount: channelCount,
                sampleRateHz: sampleRateHz,
                isDolbyAtmos: true,
                isMultichannel: true,
                isLossless: false,
                isSpatialPassthrough: isSpatialPassthrough
            )
        case kAudioFormatAC3:
            return LiveAudioFormat(
                codecName: "Dolby Digital (AC-3)",
                channelCount: channelCount,
                sampleRateHz: sampleRateHz,
                isDolbyAtmos: channelCount > 2,
                isMultichannel: channelCount > 2,
                isLossless: false,
                isSpatialPassthrough: isSpatialPassthrough
            )
        case kAudioFormatAppleLossless:
            return LiveAudioFormat(
                codecName: "ALAC Lossless",
                channelCount: channelCount,
                sampleRateHz: sampleRateHz,
                isDolbyAtmos: false,
                isMultichannel: channelCount > 2,
                isLossless: true,
                isSpatialPassthrough: isSpatialPassthrough
            )
        case kAudioFormatFLAC:
            return LiveAudioFormat(
                codecName: "FLAC Lossless",
                channelCount: channelCount,
                sampleRateHz: sampleRateHz,
                isDolbyAtmos: false,
                isMultichannel: channelCount > 2,
                isLossless: true,
                isSpatialPassthrough: isSpatialPassthrough
            )
        case kAudioFormatLinearPCM:
            return LiveAudioFormat(
                codecName: "PCM Lossless",
                channelCount: channelCount,
                sampleRateHz: sampleRateHz,
                isDolbyAtmos: false,
                isMultichannel: channelCount > 2,
                isLossless: true,
                isSpatialPassthrough: isSpatialPassthrough
            )
        case kAudioFormatMPEG4AAC, kAudioFormatMPEG4AAC_HE, kAudioFormatMPEG4AAC_HE_V2:
            return LiveAudioFormat(
                codecName: "AAC",
                channelCount: channelCount,
                sampleRateHz: sampleRateHz,
                isDolbyAtmos: false,
                isMultichannel: channelCount > 2,
                isLossless: false,
                isSpatialPassthrough: isSpatialPassthrough
            )
        case kAudioFormatOpus:
            return LiveAudioFormat(
                codecName: "Opus",
                channelCount: channelCount,
                sampleRateHz: sampleRateHz,
                isDolbyAtmos: false,
                isMultichannel: channelCount > 2,
                isLossless: false,
                isSpatialPassthrough: isSpatialPassthrough
            )
        case kAudioFormatMPEGLayer3:
            return LiveAudioFormat(
                codecName: "MP3",
                channelCount: channelCount,
                sampleRateHz: sampleRateHz,
                isDolbyAtmos: false,
                isMultichannel: channelCount > 2,
                isLossless: false,
                isSpatialPassthrough: isSpatialPassthrough
            )
        default:
            return LiveAudioFormat(
                codecName: "Audio",
                channelCount: channelCount,
                sampleRateHz: sampleRateHz,
                isDolbyAtmos: false,
                isMultichannel: channelCount > 2,
                isLossless: false,
                isSpatialPassthrough: isSpatialPassthrough
            )
        }
    }

    public static func isMultichannelMime(_ mimeType: String) -> Bool {
        let lower = mimeType.lowercased()
        return lower.contains("ec-3") || lower.contains("ac-3") || lower.contains("ec3") || lower.contains("ac3")
    }

    public static func shouldPassthroughAtmos(mode: DolbyAtmosMode, format: LiveAudioFormat?) -> Bool {
        guard mode != .off, let format else { return false }
        return format.isDolbyAtmos || format.isMultichannel
    }

    public static func inspect(asset: AVAsset) async -> LiveAudioFormat? {
        guard let tracks = try? await asset.loadTracks(withMediaType: .audio),
              let first = tracks.first
        else { return nil }
        return await inspect(track: first)
    }

    public nonisolated(nonsending) static func inspect(track: AVAssetTrack) async -> LiveAudioFormat? {
        guard let descs = try? await track.load(.formatDescriptions),
              let desc = descs.first
        else { return nil }
        let subType = CMFormatDescriptionGetMediaSubType(desc)
        let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(desc)?.pointee
        let channels = Int(asbd?.mChannelsPerFrame ?? 2)
        let rate = asbd?.mSampleRate ?? 0
        return from(formatSubType: subType, channelCount: channels, sampleRateHz: rate)
    }
}
