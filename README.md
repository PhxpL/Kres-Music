<div align="center">

<img src="Resources/AppIcon.png" alt="KresMusic" width="88" />

# KresMusic

**A free, open-source macOS app for YouTube Music.**

Built as a native desktop player with **SwiftUI**, **Rust**, and **AVFoundation**, designed around macOS 26.

[![Release](https://img.shields.io/github/v/release/PhxpL/Kres-Music?style=flat-square&label=release&color=e0814c)](https://github.com/PhxpL/Kres-Music/releases/latest)
[![macOS 26+](https://img.shields.io/badge/macOS-26%2B%20Apple%20Silicon-f29a61?style=flat-square)](https://github.com/PhxpL/Kres-Music/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-c87846?style=flat-square)](LICENSE)

<br/>

<a href="https://github.com/PhxpL/Kres-Music/releases/latest/download/KresMusic.dmg"><img src="docs/images/download.svg" height="44" alt="Download for Mac"></a>

<sub>Apple Silicon (M1+) · macOS 26+ · MIT License · Unofficial app</sub>

</div>

<br/>

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/images/hero-still.png">
    <img src="docs/images/hero-preview.gif" width="100%" alt="KresMusic on macOS">
  </picture>
</p>

## About

KresMusic is a small, personal hobby project made for listening to YouTube Music on macOS without running a browser tab. Everything is free, open source, and stays on your Mac.

## Built With

- **Swift & SwiftUI** — Native macOS 26 interface, audio engine (`AVFoundation`), widgets, and shortcuts
- **Rust** — Core library, networking, local storage, and metadata handling bridged via **UniFFI**
- **Signalsmith Stretch** — Pitch/tempo processing (MIT)

## Install

1. Download **`KresMusic.dmg`** from [Releases](https://github.com/PhxpL/Kres-Music/releases/latest).
2. Drag **KresMusic** into **Applications**.
3. On first launch, allow it in **System Settings › Privacy & Security › Open Anyway** (the app is not notarized by Apple).

Or via Homebrew:

```bash
brew install --cask phxpl/tap/kresmusic
```

*(Tap: [`PhxpL/homebrew-tap`](https://github.com/PhxpL/homebrew-tap))*

## Support (Optional)

KresMusic is completely free under the [MIT License](LICENSE). If you would like to support ongoing maintenance:

- **Star** the repository or share feedback in [Issues](https://github.com/PhxpL/Kres-Music/issues/new/choose)
- [**GitHub Sponsors**](https://github.com/sponsors/PhxpL) — monthly or one-time (0% platform fee, includes Sponsor badge)
- [**Stripe**](https://buy.stripe.com/00w4gA3ft8c8b7Y4so5os04) — one-time voluntary tip (Card / Link / **PromptPay**, no GitHub account needed)

---

> **Non-Commercial Hobby Project:** KresMusic is an unofficial, non-commercial open-source project shared with the community under the [MIT License](LICENSE). It is not affiliated with, endorsed by, or certified by Google LLC, YouTube, YouTube Music, Apple Inc., Spotify AB, Dolby Laboratories, or Discord Inc.

<p align="center">
  <a href="docs/GUIDE.md">Guide</a> ·
  <a href="https://phxpl.github.io/Kres-Music/">Website</a> ·
  <a href="https://github.com/PhxpL/Kres-Music/issues/new/choose">Issues</a> ·
  <a href="docs/TERMS.md">Terms</a> ·
  <a href="docs/PRIVACY.md">Privacy</a> ·
  <a href="SECURITY.md">Security</a>
</p>
