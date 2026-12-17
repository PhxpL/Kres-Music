# KresMusic

[![Platform](https://img.shields.io/badge/macOS-26%2B%20(Apple%20Silicon)-black?logo=apple)](https://github.com/PhxpL/KresMusic)
[![Swift](https://img.shields.io/badge/Swift-6.2%2B-F05138?logo=swift&logoColor=white)](https://swift.org)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

A native **macOS 26+ (Apple Silicon)** YouTube Music client built with **Swift 6**, **SwiftUI**, and **Liquid Glass**.

No Electron, no JVM, no ads — just native `AVFoundation` playback, real-time Audio DSP, word-synced lyrics, and a minimal desktop footprint.

![KresMusic Preview](docs/preview.png)

## Features

- **Liquid Glass UI** — Floating top player bar, lyrics/queue drawer, `MeshGradient` Now Playing view, and an always-on-top Mini Player (`Cmd+Shift+M`) with full Reduce Transparency / Motion support.
- **Audio Labs DSP** — 10-band ISO EQ (`32 Hz–16 kHz`), Vibrant Bass, automatic headroom compensation (`intelliGainComp`), algorithmic Spatial presets (`Studio`, `Wide Stage`, `Concert Hall`), custom `.wav` impulse response support, and `0.5x–2.0x` pitch-preserved playback speed.
- **Dual-Deck Playback** — Ad-free `InnerTube` stream resolution (`IOS` / `VISIONOS` HLS & progressive `audio/mp4`), `512 KB` loopback range proxy, gapless playback, `1s–12s` equal-power crossfade, `-14 LUFS` normalization, and native AirPlay 2 picker.
- **Word-Synced Lyrics** — `BetterLyrics` TTML → `lrc.red` TTML → `LRCLIB` → `YouTube Music` waterfall with per-syllable sweep and timing offset.
- **Desktop Integration** — Optional menu bar mini-controller, customizable global keyboard shortcuts, background track-change notifications with artwork, Private Session toggle, Google account / brand-channel sync, Discord Rich Presence, and Last.fm / ListenBrainz scrobbling.
- **Web Remote** — Opt-in local HTTP + WebSocket server (port `26369`, `127.0.0.1` by default) with a bundled offline Liquid Glass remote, 6-digit pairing PIN, and QR code for LAN control.

## Architecture

```mermaid
flowchart LR
    UI["SwiftUI + Liquid Glass"] --> Engine["DualDeckAudioEngine + AudioDSPProcessor"]
    Engine --> Resolver["StreamResolver"]
    Engine --> Proxy["RangeProxyServer (127.0.0.1)"]
    UI --> IT["InnerTubeClient + YouTubeAuthManager"]
    UI --> Lyrics["LyricsRepository"]
    Engine --> Integrations["RemoteControlServer · Discord · Scrobble · Notifications"]
```

## Build & Run

Requires **macOS 26.0+** on Apple Silicon (`arm64`) and **Xcode** or **Command Line Tools** (Swift 6.2+).

```bash
# Run unit tests
swift test

# Build, bundle WebRemote, and ad-hoc sign KresMusic.app
./Scripts/bundle-app.sh

# Launch
open -n build/KresMusic.app
```

## Shortcuts

| Shortcut | Action |
| --- | --- |
| `Space` | Play / Pause |
| `Cmd + L` | Expand / Minimize Now Playing |
| `Cmd + Shift + M` | Toggle Mini Player |
| `Cmd + F` | Search |
| `Cmd + Left / Right` | Previous / Next Track |
| `Cmd + ,` | Settings |
| `Esc` | Close active overlay |

Global shortcuts can be customized in **Settings → Keyboard Shortcuts**.

## Credits

- [BitChord](https://github.com/kushagrasinghx/BitChord) — InnerTube, auth, range streaming, lyrics pipeline, and Discord IPC inspiration.
- [rust-glass](https://github.com/MasterKPG/rust-glass) — Liquid Glass materials, springs, and droplet slider ported in `RustGlassEngine.swift`.
- [liquid-glass](https://github.com/bilalgursen/liquid-glass) — Design reference for the bundled Web Remote.
- [apple-design-skill](https://github.com/dickwu/apple-design-skill) — macOS Liquid Glass HIG guidelines.
- [BetterLyrics](https://github.com/boidu/BetterLyrics), [lrc.red](https://lrc.red), [LRCLIB](https://lrclib.net), [Last.fm](https://www.last.fm/api), and [ListenBrainz](https://listenbrainz.org).

## License

MIT — see [LICENSE](LICENSE).
