<div align="center">

<img src="https://capsule-render.vercel.app/api?type=waving&height=200&color=0:0B1020,45:1A2A4F,100:0EA5E9&text=KresMusic&fontColor=F8FAFC&fontSize=64&fontAlignY=38&desc=Native%20macOS%20YouTube%20Music%20%E2%80%A2%20Swift%206%20%2B%20Rust%20%2B%20Liquid%20Glass&descColor=BAE6FD&descSize=18&descAlignY=62&animation=fadeIn" alt="KresMusic Banner" width="100%" />

<br />

<a href="https://github.com/PhxpL/KresMusic">
  <img src="https://readme-typing-svg.demolab.com?font=Inter&weight=600&size=20&duration=2600&pause=900&color=38BDF8&center=true&vCenter=true&width=720&lines=Native+Swift+6.2+%2B+Rust+Edition+2024+%E2%80%94+zero+Electron;Word-synced+lyrics+%26+dual-deck+equal-power+crossfade;10-band+ISO+EQ%2C+Audio+Labs+DSP+%26+Liquid+Glass+Mini+Player;Ad-free+InnerTube+streaming+%26+local+Web+Remote" alt="KresMusic Highlights" />
</a>

<br />

[![macOS 26+ Apple Silicon](https://img.shields.io/badge/macOS-26%2B%20Apple%20Silicon-0B1020?style=for-the-badge&logo=apple&logoColor=white)](https://github.com/PhxpL/KresMusic)
[![Swift 6.2](https://img.shields.io/badge/Swift-6.2-F05138?style=for-the-badge&logo=swift&logoColor=white)](https://swift.org)
[![Rust Edition 2024](https://img.shields.io/badge/Rust-2024-DEA584?style=for-the-badge&logo=rust&logoColor=1E293B)](https://www.rust-lang.org)
[![GitHub Stars](https://img.shields.io/github/stars/PhxpL/KresMusic?style=for-the-badge&color=0EA5E9&logo=github)](https://github.com/PhxpL/KresMusic/stargazers)
[![Latest Release](https://img.shields.io/github/v/release/PhxpL/KresMusic?style=for-the-badge&color=22C55E&logo=github)](https://github.com/PhxpL/KresMusic/releases/latest)
[![MIT License](https://img.shields.io/badge/License-MIT-334155?style=for-the-badge)](LICENSE)

<p>
  <a href="#quick-start"><strong>Quick Start</strong></a> ·
  <a href="#features"><strong>Features</strong></a> ·
  <a href="#architecture"><strong>Architecture</strong></a> ·
  <a href="#keyboard-shortcuts"><strong>Shortcuts</strong></a> ·
  <a href="https://github.com/PhxpL/KresMusic/releases"><strong>Download</strong></a> ·
  <a href="https://github.com/PhxpL/KresMusic/issues"><strong>Report Bug</strong></a>
</p>

<br />

<picture>
  <img src="docs/preview.png" alt="KresMusic running on macOS with Liquid Glass UI" width="92%" />
</picture>

<sub>Native macOS 26+ YouTube Music client — no Electron, no JVM, no ads. Built with Swift 6.2, SwiftUI, Liquid Glass, AVFoundation, and an 11-crate Rust core.</sub>

</div>

---

## Features

<table>
  <tr>
    <td width="50%" valign="top">
      <h3>🪟 Liquid Glass UI &amp; Mini Player</h3>
      <p>Floating top player bar, translucent lyrics &amp; queue drawer, 3×3 <code>MeshGradient</code> Now Playing view, and an always-on-top Mini Player (<code>Cmd+Shift+M</code>). Adapts automatically to <strong>Reduce Transparency</strong> and <strong>Reduce Motion</strong>.</p>
    </td>
    <td width="50%" valign="top">
      <h3>🎚️ Audio Labs DSP</h3>
      <p>Real-time 10-band ISO EQ (<code>32 Hz–16 kHz</code>), Vibrant Bass, automatic headroom compensation (<code>intelliGainComp</code>), algorithmic spatial presets (<em>Studio</em>, <em>Wide Stage</em>, <em>Concert Hall</em>), custom <code>.wav</code> impulse responses, and <code>0.5x–2.0x</code> pitch-preserved speed.</p>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>🎧 Dual-Deck Playback</h3>
      <p>Ad-free InnerTube stream resolution (<code>IOS</code> / <code>VISIONOS</code> HLS &amp; progressive <code>audio/mp4</code>), <code>512 KB</code> loopback range proxy (<code>127.0.0.1</code>), gapless transitions, <code>1s–12s</code> equal-power crossfade, <code>-14 LUFS</code> normalization, and native AirPlay 2 output.</p>
    </td>
    <td width="50%" valign="top">
      <h3>🎤 Word-Synced Lyrics</h3>
      <p>Automatic multi-provider waterfall: <strong>BetterLyrics</strong> TTML → <strong>lrc.red</strong> TTML → <strong>LRCLIB</strong> → <strong>YouTube Music</strong>. Includes per-syllable sweep highlighting and manual timing offset adjustments.</p>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>🖥️ Desktop Integration</h3>
      <p>Optional menu bar mini-controller, customizable global keyboard shortcuts, background track notifications with artwork, Private Session mode, Google account &amp; brand-channel sync, Discord Rich Presence, and Last.fm / ListenBrainz scrobbling.</p>
    </td>
    <td width="50%" valign="top">
      <h3>📱 Bundled Web Remote</h3>
      <p>Opt-in local HTTP + WebSocket server on port <code>26369</code> (bound to <code>127.0.0.1</code> by default) with an offline Liquid Glass remote UI, 6-digit pairing PIN, and QR code for LAN phone control.</p>
    </td>
  </tr>
</table>

### Screenshots

<table>
  <tr>
    <td width="50%" align="center">
      <img src="docs/preview.png" alt="KresMusic Home view with song-tinted Liquid Glass" width="100%" /><br />
      <sub><strong>Home</strong> — Song-tinted Liquid Glass</sub>
    </td>
    <td width="50%" align="center">
      <img src="docs/home-lyrics.png" alt="KresMusic Home with word-synced lyrics drawer" width="100%" /><br />
      <sub><strong>Lyrics Drawer</strong> — Word-synced (BetterLyrics)</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img src="docs/now-playing.png" alt="KresMusic Now Playing with MeshGradient and synced lyrics" width="100%" /><br />
      <sub><strong>Now Playing</strong> — <code>MeshGradient</code> + lrc.red</sub>
    </td>
    <td width="50%" align="center">
      <img src="docs/lyrics-queue.png" alt="KresMusic Now Playing with Playing Next queue" width="100%" /><br />
      <sub><strong>Playing Next</strong> — Adaptive Queue</sub>
    </td>
  </tr>
</table>

---

## Architecture

KresMusic pairs a native **Swift 6.2 + SwiftUI** macOS shell and `AVFoundation` audio engine with an **11-crate Rust Edition 2024** workspace bridged via **UniFFI 0.29** (`KresCoreFFI.xcframework`).

```mermaid
flowchart LR
    subgraph Swift["Swift 6.2 · macOS 26+"]
        UI["SwiftUI + Liquid Glass (Sources/Rush)"]
        Engine["DualDeckAudioEngine + AudioDSPProcessor (Sources/RushCore)"]
        Proxy["RangeProxyServer (127.0.0.1 loopback)"]
    end

    subgraph Bridge["FFI Boundary"]
        UniFFI["UniFFI 0.29 · KresCoreFFI.xcframework"]
    end

    subgraph Rust["Rust Edition 2024 Workspace (rust/crates)"]
        Core["kres-domain · kres-net · kres-store"]
        Media["kres-innertube · kres-audio · kres-lyrics · kres-canvas"]
        Sync["kres-library · kres-stats · kres-integrations · kres-ffi"]
    end

    UI --> Engine
    Engine --> Proxy
    UI --> UniFFI
    Engine --> UniFFI
    UniFFI --> Core
    UniFFI --> Media
    UniFFI --> Sync
```

---

## Quick Start

### Prerequisites
- **macOS 26.0+** on Apple Silicon (`arm64`)
- **Xcode** or **Command Line Tools** with **Swift 6.2+**
- **Rust toolchain** (`cargo`) when rebuilding `KresCoreFFI.xcframework`

### Build &amp; Run

```bash
# 1. Run Swift unit tests
swift test

# 2. Run Rust workspace tests
(cd rust && cargo test --workspace)

# 3. Build Rust core, bundle WebRemote, and ad-hoc sign KresMusic.app
./Scripts/bundle-app.sh

# 4. Launch
open -n build/KresMusic.app
```

<details>
<summary><strong>Manual Build Flags &amp; Troubleshooting</strong></summary>

- **Xcode developer directory:** If `swift` points to Command Line Tools instead of Xcode, prefix commands with:
  ```bash
  DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer ./Scripts/bundle-app.sh
  ```
- **Extra Swift compiler flags:** Pass additional flags via `SWIFT_BUILD_EXTRA_FLAGS`:
  ```bash
  SWIFT_BUILD_EXTRA_FLAGS="-Xswiftc -warn-concurrency" ./Scripts/bundle-app.sh
  ```
- **LaunchServices `-600` error:** After rebuilding `KresMusic.app` in place, use `open -n build/KresMusic.app` to avoid stale LaunchServices handles.
- **Web Remote LAN control:** Enable in **Settings → Web Remote**. By default it binds strictly to `127.0.0.1:26369`; LAN access requires opting in and pairing with the generated 6-digit PIN or QR code.

</details>

---

## Keyboard Shortcuts

| Shortcut | Action |
| --- | --- |
| `Space` | Play / Pause |
| `Cmd + L` | Expand / Minimize Now Playing |
| `Cmd + Shift + M` | Toggle Mini Player |
| `Cmd + F` | Search |
| `Cmd + Left / Right` | Previous / Next Track |
| `Cmd + ,` | Open Settings |
| `Esc` | Close active overlay |

Global shortcuts can be customized in **Settings → Keyboard Shortcuts**.

---

## Community &amp; Progress

<div align="center">

### Star History

<a href="https://star-history.com/#PhxpL/KresMusic&Date">
  <img src="https://api.star-history.com/svg?repos=PhxpL/KresMusic&type=Date" alt="Star History Chart" width="80%" />
</a>

### Contributors

<a href="https://github.com/PhxpL/KresMusic/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=PhxpL/KresMusic" alt="Contributors" />
</a>

</div>

---

## Credits

### Open-Source Projects &amp; Design Inspiration
- [BitChord](https://github.com/kushagrasinghx/BitChord) — InnerTube, authentication, range streaming, lyrics pipeline, and Discord IPC inspiration.
- [Cider](https://github.com/ciderapp/Cider) — `intelliGainComp` headroom compensation and Audio Labs DSP inspiration.
- [rust-glass](https://github.com/MasterKPG/rust-glass) — Liquid Glass materials, springs, and droplet slider ported in `RustGlassEngine.swift`.
- [liquid-glass](https://github.com/bilalgursen/liquid-glass) — Design reference for the bundled Web Remote.
- [apple-design-skill](https://github.com/dickwu/apple-design-skill) — macOS Liquid Glass HIG guidelines.

### Lyrics, Scrobbling &amp; Integrations
- [BetterLyrics](https://github.com/boidu/BetterLyrics) — Word-synced TTML lyrics provider.
- [lrc.red](https://lrc.red) — Synced TTML lyrics fallback provider.
- [LRCLIB](https://lrclib.net) — Open synced/plain lyrics database.
- [Last.fm](https://www.last.fm/api) &amp; [ListenBrainz](https://listenbrainz.org) — Playback scrobbling services.
- [Discord Rich Presence](https://discord.com/developers/docs/topics/rpc) — Local IPC listening activity integration.

### Core Rust Libraries (`rust/Cargo.toml`)
- [UniFFI](https://github.com/mozilla/uniffi-rs) (`0.29`) — Cross-language Swift/Rust FFI bindings (`KresCoreFFI.xcframework`).
- [tokio](https://tokio.rs) — Async runtime for networking and background services.
- [reqwest](https://github.com/seanmonstar/reqwest) (`0.12`, `rustls-tls`, `socks`, `gzip`, `stream`) — HTTP/SOCKS5 client.
- [rusqlite](https://github.com/rusqlite/rusqlite) (`0.35`, `bundled`) — Embedded SQLite WAL database.
- [serde](https://serde.rs) / [serde_json](https://github.com/serde-rs/json) — Fast serialization &amp; JSON parsing.
- [thiserror](https://github.com/dtolnay/thiserror) (`2`), [async-trait](https://github.com/dtolnay/async-trait), and [criterion](https://github.com/bheisler/criterion.rs) (`0.8`) — Error handling, async traits, and benchmarking.

### Native Apple Frameworks (`Package.swift`)
- **Swift 6.2 &amp; SwiftUI (macOS 26+ Liquid Glass)** — Native UI, animations, and accessibility.
- **AVFoundation, AVKit, CoreMedia &amp; Accelerate (`vDSP`)** — Dual-deck audio engine, real-time 10-band EQ, spatial audio, and AirPlay 2.
- **AppKit, MediaPlayer, Network, JavaScriptCore, Security, CryptoKit, CoreImage, Carbon, WebKit &amp; UserNotifications** — Window management, Now Playing bridge, `127.0.0.1` loopback proxy, Keychain storage, QR codes, global shortcuts, login sheet, and notifications.

## License

Released under the **MIT License** — see [LICENSE](LICENSE).
