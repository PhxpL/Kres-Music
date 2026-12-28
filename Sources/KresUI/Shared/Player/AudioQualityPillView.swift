import RushCore
import SwiftUI

struct AudioQualityPillView: View {
    let appState: AppState
    let engine: DualDeckAudioEngine
    let rustCore: RustCoreBridge
    let asset: StreamAsset
    let chromeTint: Color
    let reduceTransparency: Bool
    let hasMovingCover: Bool
    @Binding var showStatsPopover: Bool
    let displaySource: (String) -> String

    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    var body: some View {
        let reduceMotion = sysReduceMotion || appState.reduceMotionOverride
        let ext = asset.url.pathExtension.uppercased()
        let fallbackCodec = asset.isLocalFile ? (ext.isEmpty ? "LOCAL" : ext) : "AAC"
        let fmt = engine.liveAudioFormat
        let codecLabel = fmt?.codecName ?? fallbackCodec
        let isAtmos = fmt?.isDolbyAtmos == true
        let shortCodec = isAtmos ? "Dolby Atmos" : (fmt?.isLossless == true ? (fmt?.codecName ?? fallbackCodec) : fallbackCodec)
        let pillText = isAtmos
            ? "Dolby Atmos"
            : (asset.bitrateKbps > 0 ? "\(shortCodec) · \(asset.bitrateKbps) kbps" : shortCodec)
        let sampleRateText = engine.liveSampleRateHz > 0
            ? String(format: "%.1f kHz", engine.liveSampleRateHz / 1000)
            : "–"

        if appState.showStatsForNerds || isAtmos {
            Button {
                showStatsPopover.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: isAtmos ? "dot.radiowaves.left.and.right" : "waveform")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(appState.accent)
                    Text(pillText)
                        .font(.kres(11, weight: isAtmos ? .bold : .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(isAtmos ? 0.96 : 0.84))
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .frame(minHeight: SystemDevice.isTouch ? 44 : nil)
                .contentShape(Capsule())
            }
            .buttonStyle(RushPressStyle(pressedScale: 0.97))
            .accessibilityLabel("Stats for nerds")
            .accessibilityValue(pillText)
            .rustGlassMaterial(
                .clear,
                in: Capsule(),
                tint: chromeTint,
                interactive: true,
                reduceTransparency: reduceTransparency,
                castsShadow: false
            )
            .popover(isPresented: $showStatsPopover, arrowEdge: SystemDevice.isTouch ? .top : .bottom) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Stats for nerds")
                        .font(.kres(13, weight: .semibold))
                        .foregroundStyle(.primary)
                    Divider()
                    pillStatRow("Source", asset.isLocalFile ? String(localized: "Local File") : displaySource(asset.clientName))
                    pillStatRow("Codec", codecLabel)
                    pillStatRow("Channels", fmt?.channelLabel ?? String(localized: "Stereo"))
                    if asset.bitrateKbps > 0 {
                        pillStatRow("Bitrate", "\(asset.bitrateKbps) kbps")
                    }
                    pillStatRow("Sample rate", sampleRateText)
                    pillStatRow(
                        "Spatial Audio",
                        fmt?.isSpatialPassthrough == true
                            ? String(localized: "Atmos Passthrough")
                            : String(localized: String.LocalizationValue(engine.dolbyAtmosMode.rawValue))
                    )
                    pillStatRow("Speed", String(format: "%.2g×", engine.playbackRate))
                    pillStatRow("Loudness", engine.loudnessNormalization ? String(localized: "Normalized") : String(localized: "Off"))
                    pillStatRow(
                        "Skip silence",
                        engine.isSkippingSilence
                            ? String(localized: "Skipping 2.5×")
                            : (engine.skipSilence ? String(localized: "On") : String(localized: "Off"))
                    )
                    pillStatRow(
                        "Audio DSP",
                        fmt?.isSpatialPassthrough == true
                            ? String(localized: "Bypassed (Atmos)")
                            : (engine.dspSettings.isAnyProcessingActive ? String(localized: "Active") : String(localized: "Bypass"))
                    )
                    pillStatRow("Proxy route", rustCore.proxyProtocol == .off ? String(localized: "Off") : "\(rustCore.proxyProtocol)")
                    if !reduceMotion {
                        pillStatRow("Canvas", hasMovingCover ? "✓" : "–")
                    }
                }
                .padding(14)
                .frame(width: 280)
            }
            .help("Stats for nerds · \(asset.isLocalFile ? "Local File" : displaySource(asset.clientName)) · \(pillText)")
        }
    }

    private func pillStatRow(_ label: LocalizedStringKey, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.kres(12))
                .foregroundStyle(.secondary)
            Spacer(minLength: 16)
            Text(value)
                .font(.kres(12, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
    }
}
