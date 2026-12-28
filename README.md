<div align="center">

<img src="Resources/AppIcon.png" alt="KresMusic" width="96" />

# KresMusic

**YouTube Music, built natively for Mac — 100% free & open source.**<br/>
SwiftUI + Rust · Liquid Glass · Word-synced lyrics · Unified Mac &amp; Smart TV Karaoke · Phone Remote.

[![Latest release](https://img.shields.io/github/v/release/PhxpL/Kres-Music?style=for-the-badge&logo=github&label=RELEASE&color=e0814c&labelColor=120d0a)](https://github.com/PhxpL/Kres-Music/releases/latest)
[![macOS 26+](https://img.shields.io/badge/MACOS-26%2B%20APPLE%20SILICON-f29a61?style=for-the-badge&logo=apple&labelColor=120d0a)](https://github.com/PhxpL/Kres-Music/releases/latest)
[![License: MIT](https://img.shields.io/badge/LICENSE-MIT-c87846?style=for-the-badge&labelColor=120d0a)](LICENSE)
[![GitHub Stars](https://img.shields.io/github/stars/PhxpL/Kres-Music?style=for-the-badge&logo=github&label=STARS&color=e3b341&labelColor=120d0a)](https://github.com/PhxpL/Kres-Music/stargazers)
[![Support KresMusic](https://img.shields.io/badge/SUPPORT-KRESMUSIC-c87846?style=for-the-badge&logo=stripe&labelColor=120d0a)](https://buy.stripe.com/00w4gA3ft8c8b7Y4so5os04)

<br/>

<a href="https://github.com/PhxpL/Kres-Music/releases/latest/download/KresMusic.dmg"><img src="docs/images/download.svg" height="48" alt="Download for Mac"></a>

<sub><b>13 MB DMG · 39 MB Native App</b> · Apple Silicon (M1+) · macOS 26+ · MIT License · Unofficial app</sub>

</div>

<br/>

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/images/hero-still.png">
    <img src="docs/images/hero-preview.gif" width="100%" alt="KresMusic native macOS player demo featuring Blinding Lights by The Weeknd">
  </picture>
  <br/>
  <sub>
    <a href="https://github.com/PhxpL/Kres-Music/releases/download/v1.3.0/KresMusic-v1.3.0-Full-Trailer.mp4"><b>▶ Watch Full 1080p Trailer (23s)</b></a>
    &nbsp;·&nbsp;
    <a href="https://phxpl.github.io/Kres-Music/"><b>Visit Landing Page</b></a>
    &nbsp;·&nbsp;
    Featuring <i>Blinding Lights — The Weeknd</i>
  </sub>
</p>

## Why KresMusic?

| | KresMusic | Typical Electron / Web Wrappers |
|---|---|---|
| **Architecture** | Native **SwiftUI + Rust** | Embedded Chromium browser |
| **App / Installer Size** | **39 MB** app (**13 MB** DMG) | Usually 150–300+ MB |
| **Design** | macOS 26 **Liquid Glass** &amp; album-reactive colors | Restyled web page |
| **Karaoke &amp; Smart TV** | Built-in **Mac + `/tv` web stage** with TV remote `OK` toggle | Not built in |
| **Party Mode &amp; Remote** | Separate **Guest QR queue** &amp; **6-digit PIN Remote** (no app needed) | Usually none or basic remote |
| **Discord Status** | Zero-setup Rich Presence built in | Often requires plugin / app ID |

## Every Feature, Free for Everyone

100% free and open source under the MIT License. Every single feature is included out of the box:

<table>
  <tr>
    <td width="50%"><img src="docs/images/karaoke.png" alt="Unified Mac and Smart TV Karaoke stage featuring Blinding Lights by The Weeknd"></td>
    <td width="50%"><img src="docs/images/phone-remote.png" alt="Phone Remote pairing with QR code and 6-digit PIN"></td>
  </tr>
  <tr>
    <td><b>Unified Mac &amp; Smart TV Karaoke</b> — Big word-synced lyrics, quieter vocals, key change &amp; TV remote <code>OK</code> menu toggle.</td>
    <td><b>Phone Remote &amp; Party Mode</b> — Pair via QR or 6-digit PIN on the same Wi-Fi. No app required.</td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/images/dolby-atmos.png" alt="Dolby Atmos and Audio Labs settings"></td>
    <td width="50%"><img src="docs/images/settings-backup.png" alt="Now Playing options and JSON backup/restore"></td>
  </tr>
  <tr>
    <td><b>Dolby Atmos &amp; Audio Labs</b> — Native Spatial Audio passthrough, 10-band EQ, AutoEq &amp; Fade Out Before Pausing.</td>
    <td><b>Now Playing &amp; Safe Backup</b> — Stats for Nerds, Queue History &amp; non-secret JSON settings backup.</td>
  </tr>
</table>

- **Notch Player &amp; Quick Search** — Dynamic Island pill under your MacBook notch with word-synced lyrics, plus global Quick Search (`⌃⌥F`) over any full-screen app and Apple Shortcuts Song Recognition (`Recognize with KresMusic`, `⌃⌥⇧F` — free native ShazamKit, zero API key).
- **Lyrics &amp; Sharing** — Word-synced lyrics, click any line to jump, on-device translation, floating &amp; behind-icons Wallpaper Desktop Lyrics, and shareable lyric cards.
- **Native Mac Feel** — Colors adapt to every album cover, plus Turntable vinyl cover, Beat Visualizer, Desktop Pet, mini player, menu bar, widget &amp; Siri.
- **Built-in Animated Guides** — Open **Settings › How to Use** for 12 interactive motion guides across Party Mode, Smart TV, Audio Labs, and Shortcuts.
- **Audio Labs** — 10-band EQ, AutoEq headphone profiles, Skip Silence, Crossfade, loudness normalization, and Trackpad Bass haptics.
- **Lock Screen &amp; Replay** — Live album Lock Screen wallpaper with controls, plus Time Machine, Habits, and shareable Artist Cards.
- **Integrations, Servers &amp; Import** — Free Discord Rich Presence, Last.fm, ListenBrainz, Subsonic / Navidrome (Beta), local files, and Apple Music / Spotify playlist import (plus Exportify CSV, M3U, and M3U8 for private Spotify playlists).

## Install

1. **[Download KresMusic.dmg](https://github.com/PhxpL/Kres-Music/releases/latest/download/KresMusic.dmg)** (`13 MB`, Apple Silicon M1+, macOS 26+)
2. Drag **KresMusic** into **Applications** and open it.
3. On first launch, go to **System Settings › Privacy &amp; Security › Open Anyway** (or run `xattr -cr /Applications/KresMusic.app` in Terminal).

Or install via Homebrew using the cask in [`Casks/kresmusic.rb`](Casks/kresmusic.rb):

```bash
brew tap phxpl/kres-music https://github.com/PhxpL/Kres-Music
brew install --cask phxpl/kres-music/kresmusic
```

## Support KresMusic (Optional Donation)

KresMusic is **100% free and open source under the MIT License**. Every feature stays free forever — voluntary donations simply help support the creator.

- **[Donate to Support KresMusic](https://buy.stripe.com/00w4gA3ft8c8b7Y4so5os04)** — 100% optional via Stripe (Card, Link, and PromptPay)
- Star [`PhxpL/Kres-Music`](https://github.com/PhxpL/Kres-Music) on GitHub
- Share it with friends or open a pull request

## Quick FAQ

<details>
<summary><b>Do I need an account?</b></summary>
No. Search, play, and use every visual/audio/karaoke feature right away. Sign in with Google only if you want to sync your YouTube Music playlists and likes.
</details>

<details>
<summary><b>Why does macOS show a warning?</b></summary>
KresMusic is not yet notarized by Apple. Always download from <a href="https://github.com/PhxpL/Kres-Music/releases/latest">PhxpL/Kres-Music Releases</a> or build from source in this repo.
</details>

<details>
<summary><b>Is it private?</b></summary>
No analytics, telemetry, or tracking servers. Your sign-in, queue, and Replay history stay locally on your Mac.
</details>

<details>
<summary><b>Is YouTube okay with this?</b></summary>
KresMusic is unofficial and not approved by Google. Consider whether to sign in with your main account.
</details>

---

> **Non-Commercial Hobby Project:** KresMusic is built purely for fun as a free, non-commercial open-source project shared with the community under the [MIT License](LICENSE) — no ads, no paywalls, and no profit model. It is unofficial and **not** affiliated with, endorsed by, or certified by Google LLC, YouTube, YouTube Music, Apple Inc., Spotify AB, Dolby Laboratories, or Discord Inc. (*"Dolby Atmos"* refers solely to macOS native Spatial Audio passthrough support.)

<p align="center">
  <a href="docs/GUIDE.md">Guide</a> ·
  <a href="https://github.com/PhxpL/Kres-Music/releases/latest">Changelog</a> ·
  <a href="https://github.com/PhxpL/Kres-Music/issues/new/choose">Report a bug</a> ·
  <a href="docs/TERMS.md">Terms</a> ·
  <a href="docs/PRIVACY.md">Privacy</a> ·
  <a href="SECURITY.md">Security</a>
</p>

<p align="center"><sub>
Lyrics: BetterLyrics, lrc.red, SimpMusic, LRCLIB · License: <a href="LICENSE">MIT</a> · <a href="THIRD_PARTY_NOTICES.md">Credits</a>
</sub></p>
