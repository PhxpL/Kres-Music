import SwiftUI

/// Interactive 3-step animated guide explaining how to open KresMusic Karaoke on any Smart TV over Wi-Fi.
struct TVKaraokeGuideView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    let tvLink: String?

    @State private var step = 0
    @State private var didCopy = false

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }

    private var displayLink: String {
        tvLink ?? "http://192.168.1.10:\(AppState.remotePort)/tv"
    }

    private struct StepInfo {
        let shortTitle: String
        let title: String
        let subtitle: String
    }

    private let steps: [StepInfo] = [
        StepInfo(
            shortTitle: "1. Same Wi-Fi",
            title: "Connect Mac & TV to the same Wi-Fi",
            subtitle: "Make sure your Mac and Smart TV are on the same home Wi-Fi network. No app install or cable is needed on the TV."
        ),
        StepInfo(
            shortTitle: "2. Open TV Link",
            title: "Open the link in your TV's browser",
            subtitle: "Launch the web browser on Samsung, LG, Android TV, or Fire TV, enter the TV link below, and tap Full Screen."
        ),
        StepInfo(
            shortTitle: "3. Sing Together",
            title: "Scan the QR code & start singing",
            subtitle: "Lyrics sync live on the TV while friends scan the QR code on screen to queue songs and send emoji cheers."
        )
    ]

    var body: some View {
        VStack(spacing: 18) {
            header
            stepTabs
            stageCard
            stepDescription
            footer
        }
        .padding(22)
        .frame(width: 560)
        .background(RushTheme.baseBackground)
        .tint(appState.accent)
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "tv.badge.wifi")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(appState.accent)
                .frame(width: 38, height: 38)
                .background(appState.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("Show Karaoke on Any TV")
                    .font(.kres(18, weight: .bold))
                    .foregroundStyle(.white)
                Text("Works with Smart TV browsers and Apple TV")
                    .font(.kres(12))
                    .foregroundStyle(.white.opacity(0.64))
            }
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(width: 28, height: 28)
                    .background(.white.opacity(0.08), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
    }

    private var stepTabs: some View {
        HStack(spacing: 8) {
            ForEach(0..<steps.count, id: \.self) { index in
                let active = step == index
                Button {
                    withAnimation(.spring(duration: 0.3)) { step = index }
                } label: {
                    Text(steps[index].shortTitle)
                        .font(.kres(12, weight: active ? .bold : .medium))
                        .foregroundStyle(active ? appState.onAccent : .white.opacity(0.74))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(
                            active ? appState.accentFill : Color.white.opacity(0.06),
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var stageCard: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { context in
            let t = reduceMotion ? 2.4 : context.date.timeIntervalSinceReferenceDate
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.08, green: 0.11, blue: 0.16), Color(red: 0.04, green: 0.05, blue: 0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                switch step {
                case 0:
                    SameWiFiGraphic(time: t, accent: appState.accent, reduceMotion: reduceMotion)
                case 1:
                    BrowserLinkGraphic(time: t, link: displayLink, accent: appState.accent, reduceMotion: reduceMotion)
                default:
                    KaraokeStageGraphic(time: t, accent: appState.accent, reduceMotion: reduceMotion)
                }
            }
            .frame(height: 236)
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(.white.opacity(0.12), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    private var stepDescription: some View {
        VStack(spacing: 8) {
            Text(steps[step].title)
                .font(.kres(16, weight: .bold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            Text(steps[step].subtitle)
                .font(.kres(13))
                .foregroundStyle(.white.opacity(0.72))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if step == 1, let tvLink {
                HStack(spacing: 8) {
                    Text(verbatim: tvLink)
                        .font(.kres(12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                    Button(didCopy ? "Copied" : "Copy TV Link") {
                        Clipboard.copy(tvLink)
                        didCopy = true
                        Task {
                            try? await Task.sleep(for: .seconds(2))
                            didCopy = false
                        }
                    }
                    .buttonStyle(.rushProminent)
                    .controlSize(.small)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.white.opacity(0.06), in: Capsule())
                .padding(.top, 2)
            }
        }
        .frame(minHeight: 74)
    }

    private var footer: some View {
        VStack(spacing: 12) {
            HStack {
                Button("Back") {
                    withAnimation(.spring(duration: 0.3)) { step = max(0, step - 1) }
                }
                .buttonStyle(.rush)
                .disabled(step == 0)

                Spacer()

                if step < steps.count - 1 {
                    Button("Next") {
                        withAnimation(.spring(duration: 0.3)) { step += 1 }
                    }
                    .buttonStyle(.rushProminent)
                } else {
                    Button("Done") { dismiss() }
                        .buttonStyle(.rushProminent)
                }
            }

            HStack(spacing: 6) {
                Image(systemName: "airplayvideo")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.55))
                Text("Apple TV / AirPlay 2 tip: Use Control Center → Screen Mirroring → Separate Display, then click Show Karaoke on TV.")
                    .font(.kres(11))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Step 1: Mac & TV on Same Wi-Fi

private struct SameWiFiGraphic: View {
    let time: TimeInterval
    let accent: Color
    let reduceMotion: Bool

    var body: some View {
        let cycle = reduceMotion ? 0.65 : time.truncatingRemainder(dividingBy: 3.4) / 3.4
        let connectedOpacity = reduceMotion ? 1.0 : min(1.0, max(0.0, (cycle - 0.35) * 3.0))

        ZStack {
            // Subtle glow behind router
            Circle()
                .fill(accent.opacity(0.18))
                .frame(width: 120, height: 120)
                .blur(radius: 26)

            // Pulsing Wi-Fi rings
            ForEach(0..<3, id: \.self) { i in
                let p = (cycle + Double(i) * 0.33).truncatingRemainder(dividingBy: 1.0)
                Circle()
                    .stroke(accent.opacity((1.0 - p) * 0.45), lineWidth: 2)
                    .frame(width: 44 + CGFloat(p) * 140, height: 44 + CGFloat(p) * 140)
            }

            // Gliding data packet Mac -> TV
            HStack(spacing: 0) {
                let travel = reduceMotion ? 0.5 : (cycle * 1.4).truncatingRemainder(dividingBy: 1.0)
                Circle()
                    .fill(Color.white)
                    .frame(width: 7, height: 7)
                    .shadow(color: accent, radius: 6)
                    .offset(x: CGFloat(travel - 0.5) * 190, y: -14)
                    .opacity(reduceMotion ? 0.9 : sin(travel * .pi))
            }

            HStack(spacing: 68) {
                // MacBook
                VStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(.white.opacity(0.09))
                            .frame(width: 104, height: 72)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(0.24), lineWidth: 1))
                        Image(systemName: "laptopcomputer")
                            .font(.system(size: 32, weight: .regular))
                            .foregroundStyle(.white)
                    }
                    Text("Mac")
                        .font(.kres(12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.8))
                }

                // Router center
                ZStack {
                    Circle()
                        .fill(accent.opacity(0.22))
                        .frame(width: 44, height: 44)
                        .overlay(Circle().stroke(accent.opacity(0.55), lineWidth: 1))
                    Image(systemName: "wifi")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(accent)
                }

                // Smart TV
                VStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(.white.opacity(0.09))
                            .frame(width: 104, height: 72)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(0.24), lineWidth: 1))
                        Image(systemName: "tv")
                            .font(.system(size: 32, weight: .regular))
                            .foregroundStyle(.white)
                    }
                    Text("Smart TV")
                        .font(.kres(12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.8))
                }
            }
            .offset(y: -12)

            // Connected badge
            HStack(spacing: 5) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.green)
                Text("Same Wi-Fi Connected")
                    .font(.kres(11, weight: .bold))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Color.green.opacity(0.18), in: Capsule())
            .overlay(Capsule().stroke(Color.green.opacity(0.45), lineWidth: 1))
            .offset(y: 78)
            .opacity(connectedOpacity)
            .scaleEffect(0.92 + 0.08 * connectedOpacity)
        }
    }
}

// MARK: - Step 2: Open TV Link in Browser

private struct BrowserLinkGraphic: View {
    let time: TimeInterval
    let link: String
    let accent: Color
    let reduceMotion: Bool

    var body: some View {
        let cycle = reduceMotion ? 0.85 : time.truncatingRemainder(dividingBy: 4.8) / 4.8
        let typingProgress = reduceMotion ? 1.0 : min(1.0, max(0.0, cycle / 0.45))
        let count = Int(Double(link.count) * typingProgress)
        let typed = String(link.prefix(max(1, count)))
        let showKaraoke = reduceMotion ? true : cycle > 0.56
        let clickPulse = (!reduceMotion && cycle > 0.46 && cycle < 0.58)

        ZStack {
            // TV bezel
            VStack(spacing: 0) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(red: 0.11, green: 0.14, blue: 0.20))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.24), lineWidth: 1.5))

                    if showKaraoke {
                        // Mini live Karaoke preview after clicking Go
                        ZStack {
                            LinearGradient(
                                colors: [accent.opacity(0.32), Color.black.opacity(0.75)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            HStack(spacing: 12) {
                                VStack(spacing: 7) {
                                    Text("Tonight we sing")
                                        .font(.kres(11, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.38))
                                    Text("Under the neon lights")
                                        .font(.kres(16, weight: .bold))
                                        .foregroundStyle(.white)
                                        .shadow(color: accent.opacity(0.8), radius: 8)
                                    Text("With everyone here")
                                        .font(.kres(11, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.38))
                                }
                                .frame(maxWidth: .infinity)

                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(.white.opacity(0.10))
                                    .frame(width: 68, height: 112)
                                    .overlay {
                                        VStack(spacing: 6) {
                                            RoundedRectangle(cornerRadius: 4)
                                                .fill(.white)
                                                .frame(width: 44, height: 44)
                                                .overlay {
                                                    Image(systemName: "qrcode")
                                                        .font(.system(size: 32))
                                                        .foregroundStyle(.black)
                                                }
                                            Text("SCAN")
                                                .font(.kres(8, weight: .bold))
                                                .foregroundStyle(.white.opacity(0.8))
                                        }
                                    }
                            }
                            .padding(14)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .padding(5)
                        .transition(.opacity)
                    } else {
                        // Browser address bar typing animation
                        VStack(spacing: 14) {
                            HStack(spacing: 8) {
                                Circle().fill(.white.opacity(0.2)).frame(width: 7, height: 7)
                                Circle().fill(.white.opacity(0.2)).frame(width: 7, height: 7)
                                Circle().fill(.white.opacity(0.2)).frame(width: 7, height: 7)
                                Spacer()
                                Text("TV Browser")
                                    .font(.kres(10, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.5))
                            }
                            .padding(.horizontal, 12)

                            HStack(spacing: 8) {
                                Image(systemName: "globe")
                                    .font(.system(size: 12))
                                    .foregroundStyle(accent)
                                Text(verbatim: typed)
                                    .font(.kres(11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                    .truncationMode(.head)
                                Spacer(minLength: 4)
                                Text("Go")
                                    .font(.kres(10, weight: .bold))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(accent, in: Capsule())
                                    .scaleEffect(clickPulse ? 0.88 : 1.0)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(accent.opacity(0.6), lineWidth: 1))
                            .padding(.horizontal, 14)
                        }
                    }
                }
                .frame(width: 344, height: 158)

                // TV Stand
                Rectangle()
                    .fill(.white.opacity(0.22))
                    .frame(width: 6, height: 14)
                RoundedRectangle(cornerRadius: 3)
                    .fill(.white.opacity(0.28))
                    .frame(width: 84, height: 5)
            }
        }
    }
}

// MARK: - Step 3: Live Karaoke + Phone Scan + Cheers

private struct KaraokeStageGraphic: View {
    let time: TimeInterval
    let accent: Color
    let reduceMotion: Bool

    var body: some View {
        let cycle = reduceMotion ? 0.5 : time.truncatingRemainder(dividingBy: 4.0) / 4.0
        let activeLine = reduceMotion ? 1 : Int(cycle * 3.0) % 3
        let scanY = reduceMotion ? 0.0 : sin(time * 3.6) * 18.0
        let cheers: [(String, CGFloat, Double)] = [
            ("🔥", -125, 0.0),
            ("❤️", -40, 0.28),
            ("🎉", 30, 0.56),
            ("👏", 80, 0.80)
        ]

        ZStack {
            // TV Karaoke Stage
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(LinearGradient(colors: [accent.opacity(0.26), .black.opacity(0.85)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 344, height: 162)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.22), lineWidth: 1.5))
                .overlay {
                    HStack(spacing: 12) {
                        VStack(spacing: 10) {
                            ForEach(0..<3, id: \.self) { i in
                                let isActive = i == activeLine
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(isActive ? Color.white : Color.white.opacity(0.25))
                                    .frame(width: isActive ? 176 : 128, height: isActive ? 12 : 8)
                                    .shadow(color: isActive ? accent.opacity(0.85) : .clear, radius: 8)
                                    .scaleEffect(isActive ? 1.05 : 1.0)
                                    .animation(.easeInOut(duration: 0.28), value: activeLine)
                            }
                        }
                        .frame(maxWidth: .infinity)

                        VStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 6)
                                .fill(.white)
                                .frame(width: 52, height: 52)
                                .overlay {
                                    Image(systemName: "qrcode")
                                        .font(.system(size: 38))
                                        .foregroundStyle(.black)
                                }
                            Text("Join Party")
                                .font(.kres(8, weight: .bold))
                                .foregroundStyle(.white.opacity(0.8))
                        }
                        .padding(8)
                        .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .padding(18)
                }
                .offset(x: -18, y: -4)

            // Floating emoji cheers
            ForEach(0..<cheers.count, id: \.self) { idx in
                let (emoji, x, delay) = cheers[idx]
                let p = reduceMotion ? 0.45 : (cycle + delay).truncatingRemainder(dividingBy: 1.0)
                Text(verbatim: emoji)
                    .font(.system(size: 24))
                    .offset(x: x, y: 70 - CGFloat(p) * 145)
                    .opacity(reduceMotion ? 0.9 : sin(p * .pi))
                    .scaleEffect(0.85 + 0.25 * sin(p * .pi))
            }

            // Phone scanning QR on bottom right
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(red: 0.08, green: 0.10, blue: 0.14))
                    .frame(width: 62, height: 104)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.45), lineWidth: 1.5))
                    .shadow(color: .black.opacity(0.45), radius: 12, y: 6)

                Image(systemName: "qrcode.viewfinder")
                    .font(.system(size: 30))
                    .foregroundStyle(.white.opacity(0.85))

                Rectangle()
                    .fill(accent)
                    .frame(width: 36, height: 2)
                    .shadow(color: accent, radius: 5)
                    .offset(y: CGFloat(scanY))
            }
            .rotationEffect(.degrees(8))
            .offset(x: 158, y: 36)
        }
    }
}
