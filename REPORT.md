# KresMusic Autonomous Pass Report

**Date:** 2026-12-30  
**Branch:** `main`  
**Commit:** `997c9f6` (`997c9f617c73db0f33956b4573be61b60af1f2e5`) — local commit only (not pushed)  
**Spec:** [SPEC.md](SPEC.md)

---

## 1. Existing Features Checked (Deduplication Inventory)

Audited `Sources/`, `WebRemote/`, `rust/crates/`, `docs/` (`ARCHITECTURE.md`, `GUIDE.md`), `README.md`, `SECURITY.md`, and recent commits (`f549ef4`, `12e1b4d`, `2a732a3`, `1d1b29a`). Confirmed KresMusic already includes:
- **Playback & Streaming:** Dual-deck gapless playback, crossfade (up to 12s), Lyric-Aware Smart Mix (`SmartTransitionPlanner`), SponsorBlock skipping, Skip Silence (`vDSP_svesq`), Loudness Normalization, smooth `VolumeCurve`, playback rate `0.5x–2.0x`, Sleep Timer (`kres-audio`), Battery Saver & Data Saver, station ambient video.
- **Audio DSP:** 10-band ISO EQ + presets, Vibrant Bass, Spatial Sound + custom `.wav` IR convolution, Late-Night Mode soft-knee DRC (`NightModeDynamics`), 29 AutoEq `HeadphoneCorrection` profiles, Dolby Atmos mode, Signalsmith Stretch key shift, Vocal Reducer.
- **Lyrics & Karaoke:** Multi-provider lyrics (`kres-lyrics` / `LyricsRepository`), word-synced & line-synced display, translation & reading/pronunciation guides, Karaoke pitch scoring, Duet mode, Lyric Card/Clip sharing.
- **macOS Surfaces & Library:** Notch / Dynamic Island player, Global Quick Search (SymSpell + decaying history), ShazamKit recognition, Mini Player, Lock Screen wallpaper & moving covers, Desktop Pet, Trackpad Bass haptics, Menu Bar Extra, Desktop Widget, Siri AppIntents, Spotify Connect (`sp_dc`), Apple Music XML & playlist file imports, Local Library (`lofty`), Subsonic/Navidrome, Replay stats, Safe JSON Backup/Restore, Web Remote (`WebRemote/index.html`) + Party Mode + Smart TV stage (`WebRemote/tv.html`), Last.fm, ListenBrainz, Discord IPC, HTTP/SOCKS5 proxy.
- *(Note: `workers/` and `design-audit-report.md` were not present in the repository.)*

---

## 2. Prior-Art Research Summary

| Candidate Idea | Existing Prior Art & UX Pitfalls | Differentiation Built / Outcome |
| --- | --- | --- |
| **Per-Output-Device Audio Profiles & AutoEq** | *SoundSource* ($49, ACE system extension requiring Recovery security downgrade), *eqMac* (HAL virtual driver causing volume-key lag/disconnects), *CoreEQ*. Neither *Pear Desktop* nor *Kaset* has per-device AutoEq. Pitfalls: Bluetooth reconnect amnesia, stacked-EQ UI confusion, headphone EQ blasting speakers. | **Built.** Read-only CoreAudio default-output & built-in jack (`'hdpn'`) monitoring inside KresMusic's own `MTAudioProcessingTap` pipeline (zero kexts/virtual drivers), `HeadphoneCorrection.match(deviceName:)` auto-matching, **Safe Speaker Guard**, and active device status in Audio Labs & Quick Controls. |
| **Lyric-Anchored A–B Practice Loop + Tempo Ramp** | *Amazing Slow Downer*, *Anytune*. Neither *Pear Desktop* nor *Kaset* supports lyric-anchored A–B looping. Pitfalls: cluttered tiny sliders, local-file-only friction, lyrics ignoring loop boundaries, sticky loops hijacking subsequent songs. | **Built.** 1-click `"Loop This Line"` / `"Set Loop Start (A)"` / `"Set Loop End (B)"` right from synced lyric lines, sample-accurate `AVPlayer.addBoundaryTimeObserver` looping, optional `+5%` / `+10%` progressive tempo ramp every 2 loops, auto-reset on track change, and 64-track bookmark restore. |
| **Built-in Ambient Soundscape Mixer + Focus Timer** | *Noisli*, *Endel*, *Noise Player*. | Deferred (lower leverage for a dedicated YouTube Music player than core audio/DSP and practice workflows). |
| **YouTube Offline Caching** | *Pear Desktop*. Explicitly noted as unsupported in `docs/GUIDE.md`. | Excluded to preserve project boundaries. |

---

## 3. What Was Built

### Feature 1: Per-Output-Device Audio Profiles & Automatic AutoEq Matching
- **`HeadphoneCorrection.match(deviceName:)`** ([HeadphoneCorrection.swift](Sources/RushCore/Sound/HeadphoneCorrection.swift)): Token-boundary + model-specificity matching across all 29 AutoEq profiles (e.g., `"Leo’s AirPods Pro 2"` → `"Apple AirPods Pro 2"`, `"WH-1000XM5"` → `"Sony WH-1000XM5"`), ignoring speakers.
- **`AudioDeviceProfileManager` & `CoreAudioOutputMonitor`** ([AudioDeviceProfileManager.swift](Sources/RushCore/Playback/AudioDeviceProfileManager.swift), [CoreAudioOutputMonitor.swift](Sources/RushCore/Playback/CoreAudioOutputMonitor.swift), [Package.swift](Package.swift)): Monitors `kAudioHardwarePropertyDefaultOutputDevice` and built-in headphone jack `kAudioDevicePropertyDataSource`, persists up to 64 device DSP profiles, applies **Safe Speaker Guard** (`headphones = nil` on speakers/displays), preserves transient karaoke/visualizer flags (`reducesVocals`, `keyShift`, `keepsSound`), and exposes `"rush.audio.perDeviceProfilesEnabled"` in [BackupManager.swift](Sources/KresUI/State/BackupManager.swift).
- **UI:** [AudioLabsPracticeAndDeviceCards.swift](Sources/KresUI/Shared/Player/AudioLabsPracticeAndDeviceCards.swift), [AudioLabsSheet.swift](Sources/KresUI/Shared/Player/AudioLabsSheet.swift), [AudioQuickControlsPopover.swift](Sources/KresUI/Shared/Player/AudioQuickControlsPopover.swift).

### Feature 2: Lyric-Anchored A–B Practice Loop with Progressive Tempo Ramp
- **`ABLoopConfig` & `ABLoopBookmarkStore`** ([ABLoopState.swift](Sources/RushCore/Playback/ABLoopState.swift)): Pure state machine enforcing minimum `0.4s` span, `recordLoopCompletion(currentRate:)` progressive speed stepping, `lyricLineRange` / `lyricSpanRange` / `containsLine` helpers, and 64-track LRU bookmark persistence.
- **Engine Integration** ([DualDeckAudioEngine+ABLoop.swift](Sources/RushCore/Playback/DualDeckAudioEngine+ABLoop.swift), [DualDeckAudioEngine.swift](Sources/RushCore/Playback/DualDeckAudioEngine.swift), [DualDeckAudioEngine+Crossfade.swift](Sources/RushCore/Playback/DualDeckAudioEngine+Crossfade.swift), [DualDeckAudioEngine+Queue.swift](Sources/RushCore/Playback/DualDeckAudioEngine+Queue.swift)): Sample-accurate `AVPlayer.addBoundaryTimeObserver` + periodic fallback, crossfade/end-of-track suppression while looping, and automatic deactivation on track change.
- **UI:** Lyric line context-menu actions (`Loop This Line`, `Set Loop Start (A)`, `Set Loop End (B)`, `Clear A–B Loop`), leading accent loop indicator in [LyricLineViews.swift](Sources/KresUI/Shared/Player/LyricLineViews.swift), compact loop banner in [WordSyncedLyricsView.swift](Sources/KresUI/Shared/Player/WordSyncedLyricsView.swift), and Audio Labs / Quick Controls cards.

---

## 4. Security Audit Findings & Fixes

Audited `RemoteControlServer`, `RemoteControlServer+Party`, `RemotePairing`, `RangeProxyServer`, `AppNetwork`, `KeychainStore`, `SessionPrivacy`, `SpotifyAuthManager`, `SpotifyLoginSheet`, `YouTubeLoginWebView`, `SubsonicClient`, `WebRemote/`, `AudioDSPProcessor`, and `rust/crates/`.

1. **Spotify Cookie Domain Suffix Bypass (`SpotifyLoginSheet.swift` / `SpotifyAuthManager.swift`):**
   - *Finding:* `cookie.domain.lowercased().hasSuffix("spotify.com")` accepted lookalike domains such as `evilspotify.com`.
   - *Fix:* Added `SpotifyAuthManager.isTrustedCookieDomain(_:)` requiring exact `"spotify.com"` or `".spotify.com"` suffix, and switched `SpotifyLoginSheet` to it.
2. **Local `RangeProxyServer` Exposure & Resource Guards (`RangeProxyServer.swift`):**
   - *Finding:* Local range proxy accepted arbitrary HTTP methods, did not reject browser `Origin` or non-loopback `Host` headers, lacked idle header timeouts, had no path/UUID validation, and could accept arbitrarily huge unranged HTTP 200 responses.
   - *Fix:* Enforced 5s header deadline, `GET`/`HEAD`-only (`405`), `Origin` rejection + loopback `Host` check (`403`) via `isTrustedLocalRequest(host:origin:)`, strict 32-hex `streamId` check, and 128 MB cap on unranged HTTP 200 responses.
3. **Web Remote HTTP Request Path Hygiene (`RemoteControlServer.swift`):**
   - *Finding:* `rawPath` was interpolated into `"http://localhost\(rawPath)"` without verifying a leading `/` or length/control-char bounds, risking URL userinfo/authority confusion on malformed requests.
   - *Fix:* Rejected paths not starting with `/`, exceeding `2,048` chars, or containing ASCII control characters with `400 Bad Request`.
4. **Custom IR File Validation (`AudioDSPSettings.swift`):**
   - *Finding:* `loadAndNormalizeIR(fromPath:)` passed arbitrary paths straight to `AVAudioFile` without verifying regular-file status or size.
   - *Fix:* Enforced regular-file check and `16 MB` ceiling before opening `AVAudioFile`.

*(Note: `WebRemote/index.html` and `WebRemote/tv.html` had zero `innerHTML`/`eval` DOM XSS sinks and strip pairing/TV tokens via `history.replaceState`.)*

---

## 5. Performance Improvements Made

1. **SIMD Vectorization of Real-Time `SoundAnalyzer` ([SoundAnalyzer.swift](Sources/RushCore/Sound/SoundAnalyzer.swift)):**
   - Replaced the 2,048-iteration scalar power-accumulation & Hann-windowing loop in `analyze(_:elapsed:)` and the decay loop in `rest(elapsed:)` with `Accelerate` (`vDSP_svesq`, `vDSP_vmul`, `vDSP_vsmul`).
2. **O(1) Headroom Attenuation Fast-Path ([AudioDSPSettings.swift](Sources/RushCore/Playback/AudioDSPSettings.swift)):**
   - Added `hasAnyPositiveEQGain(_:)` short-circuit in `headroomAttenuationDb`, skipping the 256-frequency × up to 22-biquad trigonometric sweep whenever Spatial Sound is off and all active EQ/Headphone gains are `<= 0.05 dB`.
3. **Zero-Polling Loop Triggering ([DualDeckAudioEngine+ABLoop.swift](Sources/RushCore/Playback/DualDeckAudioEngine+ABLoop.swift)):**
   - Used `AVPlayer.addBoundaryTimeObserver(forTimes:)` for A–B loop jump timing so zero extra timer polling occurs when idle or between loop boundaries.

---

## 6. Verification Results

All checks below ran after the final edit:

- **`swift build`**: Passed cleanly (`Build complete!`).
- **`swift test`**:
  - `RushTests`: **461 tests in 71 suites passed** (including new `AudioDeviceProfileTests`, `ABLoopTests`, and expanded `SecurityGuardTests`).
  - `KresUITests`: **113 tests in 23 suites passed**.
- **`swiftlint lint --strict`** on all 7 new Swift files: **0 violations, 0 serious**.
- **Rust workspace (`rust/`)**:
  - `cargo clippy --workspace --all-targets`: Passed with 0 errors.
  - `cargo test --workspace`: Passed (0 failures).
  - `cargo deny check licenses`: `licenses ok`.
  - `cargo audit`: 0 vulnerabilities; 2 pre-existing unmaintained-crate warnings (`basic-toml` `RUSTSEC-2026-0374`, `paste` `RUSTSEC-2024-0436`).
