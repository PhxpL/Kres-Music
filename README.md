# KresMusic

A native **macOS 26+ (Apple Silicon)** YouTube Music client built with **Swift 6**, **SwiftUI**, and Apple's **Liquid Glass** design system.

No Electron, no JVM, no ads — just native `AVFoundation` playback, word-synced karaoke lyrics, Google account & brand-channel sync, Discord Rich Presence, and Last.fm / ListenBrainz scrobbling.

---

## Features

- **Native macOS 26+ Liquid Glass UI:** Floating Liquid Glass player bar, full-width content scrolling underneath, song-color-tinted glass chrome when playing, neutral transparent glass when idle, and an animated `3×3` `MeshGradient` Now Playing view.
- **Ad-Free Streaming (`InnerTube` + `AVFoundation`):** Resolves native Apple HLS (`IOS` / `VISIONOS`) and `audio/mp4` AAC streams with `JavaScriptCore` cipher fallback and a `512 KB` chunked local range proxy (`RangeProxyServer`).
- **Dual-Deck Audio Engine:** Gapless playback, `1s–12s` equal-power crossfade, `-14 LUFS` loudness normalization, and macOS media keys / Control Center (`MPNowPlayingInfoCenter`) integration.
- **Word-Synced Karaoke Lyrics:** Priority waterfall (`BetterLyrics` TTML → `lrc.red` TTML → `LRCLIB` → `YouTube Music`) with per-syllable sweep, duet alignment, background vocals, and manual timing offset (`-0.2s` / `+0.2s`).
- **Google Account & Brand Channel Sync:** `WKWebView` sign-in with macOS Keychain persistence, `SAPISIDHASH` request signing, `DataSyncId` normalization, and multi-channel switching.
- **Integrations:** Local Discord Rich Presence (`AF_UNIX` `discord-ipc-0..9`, no token required), Last.fm Audioscrobbler 2.0, and ListenBrainz.

---

## Requirements & Build

- **macOS 26.0+** (Apple Silicon `arm64`)
- **Xcode** (Swift 6.2+)

```bash
# Run unit tests
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test

# Build & ad-hoc sign KresMusic.app
./Scripts/bundle-app.sh

# Launch
open -n build/KresMusic.app
```

---

## Keyboard Shortcuts

| Shortcut | Action |
| --- | --- |
| `Space` | Play / Pause |
| `Cmd + L` | Expand / Minimize Now Playing |
| `Cmd + F` | Search |
| `Cmd + Left / Right` | Previous / Next Track |
| `Cmd + ,` | Settings |
| `Esc` | Close active overlay / panel |

---

## Credits & Acknowledgments

KresMusic is built on the shoulders of awesome open-source projects and APIs:

- **[BitChord](https://github.com/kushagrasinghx/BitChord)** by **kushagrasinghx** — Inspiration for the desktop UI architecture, InnerTube `PlayerClient` catalog, `SAPISIDHASH` & `DataSyncId` session handling, `512 KB` chunked range streaming, TTML word-synced lyrics pipeline, and Discord IPC framing.
- **[BetterLyrics](https://github.com/boidu/BetterLyrics)** — Apple Music TTML word-synced lyrics API.
- **[lrc.red](https://lrc.red)** — ISRC-indexed Apple Music TTML lyrics catalog.
- **[LRCLIB](https://lrclib.net)** (`tranxuanthang/lrclib`) — Open-source synced & plain lyrics database.
- **[Last.fm](https://www.last.fm/api)** & **[ListenBrainz](https://listenbrainz.org)** — Scrobbling APIs.

---

## License

MIT License — see [LICENSE](LICENSE).
