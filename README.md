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
  <a href="#download"><strong>Download</strong></a> ·
  <a href="#features"><strong>Features</strong></a> ·
  <a href="#known-limitations"><strong>Limitations</strong></a> ·
  <a href="#build-from-source"><strong>Build</strong></a> ·
  <a href="#keyboard-shortcuts"><strong>Shortcuts</strong></a> ·
  <a href="https://github.com/PhxpL/KresMusic/issues"><strong>Report a bug</strong></a>
</p>

<br />

<picture>
  <img src="docs/preview.png" alt="KresMusic running on macOS with Liquid Glass UI" width="92%" />
</picture>

<sub>A native YouTube Music client for macOS 26+. No Electron, no JVM.</sub>

</div>

---

## Download

1. Get `KresMusic.dmg` from the [latest release](https://github.com/PhxpL/KresMusic/releases/latest).
2. Open it and drag **KresMusic.app** to **Applications**.
3. The app is ad-hoc signed. If Gatekeeper blocks the first launch, right-click the app and choose **Open**, or run:

```bash
xattr -dr com.apple.quarantine /Applications/KresMusic.app
```

Requires macOS 26.0 or later on Apple Silicon. Sign in with your Google account to get your library, Liked Music and playlists.

---

## Features

**Listening**
- YouTube Music home, explore, search, albums, artists and playlists, with brand-channel switching
- Gapless playback or a 1–12 s equal-power crossfade, and `-14 LUFS` loudness normalization
- AirPlay 2 output and a sleep timer, including "end of track"

**Sound (Audio Labs)**
- 10-band EQ, bass boost, spatial presets and custom `.wav` impulse responses
- `0.5x–2.0x` speed with pitch preserved

**Lyrics**
- Word-synced where the provider has it: BetterLyrics, lrc.red, LRCLIB, then YouTube Music
- Translation and a manual timing offset

**On the desktop**
- Liquid Glass player bar, full-screen Now Playing and an always-on-top Mini Player
- Menu bar controller, configurable global shortcuts, track notifications
- Private Session, Discord Rich Presence, Last.fm and ListenBrainz scrobbling
- Listening stats (Replay), stored on your Mac

**Network and remote control**
- HTTP or SOCKS5 proxy with no direct fallback
- Optional Web Remote on port `26369`, bound to `127.0.0.1` unless you allow LAN access, which is paired with a PIN or QR code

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

## Known limitations

- **Local Library** indexes your audio files but cannot play them yet.
- **Downloads** has a list, but the app has no button to download a track yet.
- **Skip Silence** is shown in Audio Labs as coming soon.
- While a proxy is on, tracks that only offer HLS are refused, and Discord and browser connections do not go through it.

KresMusic is an unofficial client and is not affiliated with Google or YouTube.

---

## Build from source

You need macOS 26+ on Apple Silicon, Swift 6.2+ (Xcode or Command Line Tools) and a Rust toolchain with the `aarch64-apple-darwin` target.

```bash
# Build the Rust core, bundle and ad-hoc sign the app
./Scripts/bundle-app.sh

# Launch it
open -n build/KresMusic.app

# Tests (run after the first build, which creates the Rust framework)
swift test
(cd rust && cargo test --workspace)

# Make a DMG
./Scripts/build-dmg.sh
```

If `swift` points at the Command Line Tools instead of Xcode, prefix a command with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

---

## Architecture

The app is Swift. A Rust workspace, reached through UniFFI, handles local data and a few services.

```mermaid
flowchart LR
    subgraph Swift["Swift 6.2"]
        UI["SwiftUI app (Sources/Rush)"]
        Core["RushCore: YouTube Music, playback, DSP, lyrics, integrations"]
    end
    subgraph Rust["Rust (rust/crates)"]
        FFI["kres-ffi (UniFFI)"]
        Crates["library, stats, sleep timer, proxy, translation, canvas"]
    end
    UI --> Core
    UI --> FFI
    FFI --> Crates
```

See [docs/RUST_ARCHITECTURE_DESIGN.md](docs/RUST_ARCHITECTURE_DESIGN.md) for the layout and [CONTRIBUTING.md](CONTRIBUTING.md) to help.

---

## Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| `Space` or `Cmd + P` | Play / Pause |
| `Cmd + .` | Stop |
| `Cmd + Left` / `Right` | Previous / Next track |
| `Cmd + Option + Left` / `Right` | Seek 10 s back / forward |
| `Cmd + Up` / `Down` | Volume up / down |
| `Cmd + L` | Open or close Now Playing |
| `Cmd + Option + U` | Queue panel |
| `Cmd + Shift + M` | Mini Player |
| `Cmd + E` | Audio Labs |
| `Cmd + I` | Song Info |
| `Cmd + Shift + P` | Private Session |
| `Cmd + F` | Search |
| `Cmd + [` / `]` | Back / Forward |
| `Cmd + R` | Refresh page |
| `Cmd + ,` | Settings |

Global shortcuts are set in **Settings → Global Keyboard Shortcuts**.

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
- **AppKit, MediaPlayer, Network, Security, CryptoKit, CoreImage, Carbon, WebKit &amp; UserNotifications** — Window management, Now Playing bridge, `127.0.0.1` loopback proxy, owner-only credential storage, QR codes, global shortcuts, login sheet, and notifications.

## License

Released under the **MIT License** — see [LICENSE](LICENSE).
