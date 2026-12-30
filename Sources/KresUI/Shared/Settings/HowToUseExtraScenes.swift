import SwiftUI

// MARK: - Additional Guide Motion Artwork Scenes

extension GuideMotionArtwork {
    // 7. AutoEq & Feel the Bass (3 steps)
    @ViewBuilder
    func audioLabsScene(phase: Double, wave: Double) -> some View {
        switch step {
        case 0:
            VStack(spacing: 12) {
                badgeTile("headphones", label: "AutoEq Target", highlighted: true)
                HStack(spacing: 6) {
                    ForEach(0..<9, id: \.self) { i in
                        let target = [24, 34, 28, 18, 22, 32, 38, 26, 20][i]
                        RoundedRectangle(cornerRadius: 3)
                            .fill(accent)
                            .frame(width: 12, height: CGFloat(target) * (0.7 + wave * 0.35))
                    }
                }
                .frame(height: 44)
            }
        case 1:
            VStack(spacing: 12) {
                HStack(spacing: 14) {
                    ForEach(0..<5, id: \.self) { i in
                        let pos = sin(time * 2.8 + Double(i) * 1.1) * 18
                        ZStack {
                            Capsule().fill(.white.opacity(0.14)).frame(width: 5, height: 64)
                            Circle().fill(accent).frame(width: 14, height: 14).offset(y: reduceMotion ? CGFloat(i - 2) * 8 : CGFloat(pos))
                        }
                    }
                }
                pillBadge("EQ · Bass · Speed · Timer", accent: accent)
            }
        default:
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    let p = (phase + Double(i) * 0.33).truncatingRemainder(dividingBy: 1.0)
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(accent.opacity((1 - p) * 0.65), lineWidth: 2)
                        .frame(width: 110 + CGFloat(p) * 90, height: 66 + CGFloat(p) * 56)
                }
                RoundedRectangle(cornerRadius: 14)
                    .fill(.white.opacity(0.10))
                    .frame(width: 128, height: 76)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.3), lineWidth: 1.2))
                    .overlay(Text("Trackpad Bass").font(.kres(11, weight: .bold)).foregroundStyle(.white))
            }
        }
    }

    // 8. Lyrics & Translation (3 steps)
    @ViewBuilder
    func lyricsScene(phase: Double, wave: Double) -> some View {
        switch step {
        case 0:
            VStack(spacing: 10) {
                Text("Tonight we sing along").font(.kres(12, weight: .semibold)).foregroundStyle(RushTheme.tertiaryText)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Text("Every word lights up live")
                            .font(.kres(18, weight: .bold))
                            .foregroundStyle(RushTheme.tertiaryText)
                        Text("Every word lights up live")
                            .font(.kres(18, weight: .bold))
                            .foregroundStyle(.white)
                            .mask(alignment: .leading) {
                                Rectangle().frame(width: geo.size.width * (reduceMotion ? 0.7 : min(1, phase * 1.15)))
                            }
                    }
                    .frame(maxWidth: .infinity)
                }
                .frame(width: 240, height: 26)
                Text("Right on the beat").font(.kres(12, weight: .semibold)).foregroundStyle(RushTheme.tertiaryText)
            }
        case 1:
            VStack(spacing: 8) {
                Text("Under the neon lights").font(.kres(17, weight: .bold)).foregroundStyle(.white)
                Text("Beneath the glowing city sky")
                    .font(.kres(12.5, weight: .semibold))
                    .foregroundStyle(accent)
                    .opacity(0.75 + wave * 0.25)
                pillBadge("Translation + Pronunciation", accent: accent)
            }
        default:
            ZStack {
                RoundedRectangle(cornerRadius: 14)
                    .fill(.white.opacity(0.06))
                    .frame(width: 250, height: 118)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.18), lineWidth: RushTheme.hairlineWidth))
                    .overlay(alignment: .topLeading) {
                        HStack(spacing: 5) {
                            Circle().fill(.red.opacity(0.7)).frame(width: 7, height: 7)
                            Circle().fill(.yellow.opacity(0.7)).frame(width: 7, height: 7)
                            Circle().fill(.green.opacity(0.7)).frame(width: 7, height: 7)
                        }
                        .padding(10)
                    }
                Text("Cover & Lyrics Full Screen")
                    .font(.kres(12.5, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(accent.opacity(0.3), in: Capsule())
                    .overlay(Capsule().stroke(accent, lineWidth: RushTheme.hairlineWidth))
                    .offset(y: reduceMotion ? 6 : CGFloat(wave * 10 - 5))
            }
        }
    }

    // 9. Turntable & Desktop Pet (3 steps)
    @ViewBuilder
    func visualsScene(phase: Double, wave: Double) -> some View {
        switch step {
        case 0:
            ZStack {
                Circle()
                    .fill(Color.black.opacity(0.85))
                    .frame(width: 108, height: 108)
                    .overlay(Circle().stroke(accent.opacity(0.55), lineWidth: 2.5))
                    .overlay(Circle().stroke(.white.opacity(0.1), lineWidth: 1).padding(14))
                    .overlay(Circle().fill(accent).frame(width: 28, height: 28))
                    .overlay(Circle().fill(.black).frame(width: 7, height: 7))
                    .rotationEffect(.degrees(reduceMotion ? 0 : time * 54))
                Capsule()
                    .fill(.white.opacity(0.85))
                    .frame(width: 5, height: 62)
                    .rotationEffect(.degrees(-28), anchor: .top)
                    .offset(x: 42, y: -12)
            }
        case 1:
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(0..<10, id: \.self) { i in
                    let h = 14 + abs(sin(time * 3.8 + Double(i) * 0.65)) * 54
                    RoundedRectangle(cornerRadius: 4)
                        .fill(LinearGradient(colors: [accent, .white.opacity(0.8)], startPoint: .bottom, endPoint: .top))
                        .frame(width: 12, height: reduceMotion ? 34 : h)
                }
            }
            .frame(height: 76)
        default:
            ZStack {
                Image(systemName: "pawprint.fill")
                    .font(.system(size: 46))
                    .foregroundStyle(accent)
                    .offset(y: reduceMotion ? 0 : -CGFloat(wave) * 18)
                Text(verbatim: "♪")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                    .offset(x: 44, y: reduceMotion ? -20 : -CGFloat(wave) * 28 - 10)
                    .opacity(0.5 + wave * 0.5)
                Text(verbatim: "♫")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(accent)
                    .offset(x: -44, y: reduceMotion ? -14 : -CGFloat(1 - wave) * 24 - 8)
            }
        }
    }

    // 10. Lock Screen & Replay (3 steps)
    @ViewBuilder
    func lockScreenScene(phase: Double, wave: Double) -> some View {
        switch step {
        case 0:
            RoundedRectangle(cornerRadius: 16)
                .fill(.white.opacity(0.08))
                .frame(width: 96, height: 132)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.28), lineWidth: 1.2))
                .overlay {
                    VStack(spacing: 8) {
                        Text("09:41").font(.kres(18, weight: .bold)).foregroundStyle(.white)
                        RoundedRectangle(cornerRadius: 8).fill(accent.opacity(0.75)).frame(width: 56, height: 56)
                        HStack(spacing: 10) {
                            Image(systemName: "backward.fill").font(.system(size: 10))
                            Image(systemName: "pause.fill").font(.system(size: 11))
                            Image(systemName: "forward.fill").font(.system(size: 10))
                        }
                        .foregroundStyle(.white.opacity(0.9))
                    }
                }
        case 1:
            VStack(spacing: 10) {
                HStack(alignment: .bottom, spacing: 10) {
                    ForEach(0..<5, id: \.self) { i in
                        let base: [CGFloat] = [28, 44, 72, 52, 38]
                        RoundedRectangle(cornerRadius: 5)
                            .fill(i == 2 ? accent : accent.opacity(0.45))
                            .frame(width: 22, height: base[i] * (0.75 + wave * 0.28))
                    }
                }
                .frame(height: 82)
                Text("Top Artists & Habits").font(.kres(11, weight: .semibold)).foregroundStyle(.white.opacity(0.78))
            }
        default:
            RoundedRectangle(cornerRadius: 16)
                .fill(LinearGradient(colors: [accent.opacity(0.38), Color.black.opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 170, height: 112)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(accent.opacity(0.6), lineWidth: 1.2))
                .overlay {
                    VStack(spacing: 8) {
                        Image(systemName: "music.note").font(.system(size: 22, weight: .bold)).foregroundStyle(.white)
                        Text("Artist Card").font(.kres(13, weight: .bold)).foregroundStyle(.white)
                        pillBadge("Share", accent: accent)
                    }
                }
                .rotationEffect(.degrees(reduceMotion ? 0 : (wave - 0.5) * 6))
        }
    }

    // 11. Phone Remote (3 steps)
    @ViewBuilder
    func phoneRemoteScene(phase: Double, wave: Double) -> some View {
        switch step {
        case 0:
            VStack(spacing: 10) {
                togglePill("Remote Control", on: true)
                togglePill("Allow Phones on Wi-Fi", on: wave > 0.35)
            }
        case 1:
            HStack(spacing: 22) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10).fill(.white).frame(width: 72, height: 72)
                    Image(systemName: "qrcode").font(.system(size: 54)).foregroundStyle(.black)
                }
                VStack(spacing: 6) {
                    Text("6-Digit PIN").font(.kres(10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.65))
                    HStack(spacing: 4) {
                        ForEach(Array(["4", "8", "2", "9", "1", "3"].enumerated()), id: \.offset) { idx, digit in
                            let lit = reduceMotion ? true : Int(phase * 6) >= idx
                            Text(verbatim: digit)
                                .font(.kres(14, weight: .bold, design: .monospaced))
                                .foregroundStyle(lit ? .white : .white.opacity(0.3))
                                .frame(width: 22, height: 30)
                                .background(lit ? accent.opacity(0.28) : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
            }
        default:
            HStack(spacing: 26) {
                RoundedRectangle(cornerRadius: 14)
                    .fill(.white.opacity(0.09))
                    .frame(width: 64, height: 106)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.3), lineWidth: 1.5))
                    .overlay {
                        VStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 5).fill(accent.opacity(0.8)).frame(width: 34, height: 34)
                            Image(systemName: wave > 0.5 ? "pause.circle.fill" : "play.circle.fill")
                                .font(.system(size: 20)).foregroundStyle(.white)
                        }
                    }
                transferDots(phase: phase)
                badgeTile("laptopcomputer", label: "Mac", highlighted: true)
            }
        }
    }

    // 12. Discord & Backup (3 steps)
    @ViewBuilder
    func connectScene(phase: Double, wave: Double) -> some View {
        switch step {
        case 0:
            HStack(spacing: 18) {
                badgeTile("music.note", label: "KresMusic", highlighted: true)
                transferDots(phase: phase)
                HStack(spacing: 10) {
                    Image(systemName: "gamecontroller.fill").font(.system(size: 20)).foregroundStyle(.indigo)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Listening to").font(.kres(10, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
                        Text("Crawling").font(.kres(12, weight: .bold)).foregroundStyle(.white)
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.indigo.opacity(0.55), lineWidth: RushTheme.hairlineWidth))
            }
        case 1:
            HStack(spacing: 22) {
                VStack(spacing: 6) {
                    pillBadge("Last.fm", accent: .red)
                    Text(verbatim: "\(reduceMotion ? 128 : 120 + Int(phase * 10)) scrobbles")
                        .font(.kres(10, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.72))
                }
                VStack(spacing: 6) {
                    pillBadge("ListenBrainz", accent: .orange)
                    Text(verbatim: "\(reduceMotion ? 128 : 120 + Int(phase * 10)) synced")
                        .font(.kres(10, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.72))
                }
            }
        default:
            HStack(spacing: 20) {
                badgeTile("doc.text.fill", label: "backup.json", highlighted: true)
                transferDots(phase: phase)
                badgeTile("checkmark.seal.fill", label: "Restored", highlighted: wave > 0.4)
            }
        }
    }
}
