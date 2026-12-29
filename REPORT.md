# KresMusic Autonomous Pass Report (Pass 2)

**Date:** 2026-12-30  
**Branch:** `main` (local commit only — not pushed)  
**Spec:** [SPEC.md](SPEC.md)

---

## 1. Existing Features Checked (Deduplication Inventory)

Audited `Sources/`, `WebRemote/`, `rust/crates/`, `docs/`, previous `REPORT.md`, and recent commits (`edc608c`, `997c9f6`, `f45e4c1`, `12e1b4d`). Confirmed KresMusic already includes:
- Dual-deck gapless playback, crossfade, Smart Mix, SponsorBlock, Skip Silence, Loudness Norm, `VolumeCurve`, Battery & Data Saver, Station ambient video.
- 10-band ISO EQ, Vibrant Bass, Spatial Sound + custom `.wav` IR, Late-Night Mode DRC, 29 AutoEq profiles + **per-device AutoEq profiles (`AudioDeviceProfileManager`)**, Dolby Atmos, Key Shift, Vocal Reducer.
- **Lyric-Anchored A–B Practice Loop (`ABLoopState`)** + tempo ramp, **`RushMotionEngine`** (OKLCH mesh, analytical spring solver).
- Multi-provider lyrics, word-synced display, translation, reading guides, Karaoke scoring, Duet, Lyric Card/Clip sharing.
- Notch player, Quick Search, ShazamKit recognition, redesigned borderless Mini Player, Lock Screen wallpaper, Moving Covers, Desktop Pet, Trackpad Bass, Menu Bar Extra, Widget, Siri AppIntents, Spotify Connect (`sp_dc`), Apple Music XML & playlist file imports, Local Library, Subsonic/Navidrome, Replay stats, Backup/Restore, Web Remote + Party Mode + TV stage, Last.fm, ListenBrainz, Discord IPC, HTTP/SOCKS5 proxy.
- *(Note: `workers/` and `design-audit-report.md` were not present; uncommitted `KresBrandLogo` WIP was left untouched.)*

---

## 2. Prior-Art Research Summary

| Candidate Idea | Prior Art & UX Pitfalls | Outcome |
| --- | --- | --- |
| **Per-Track Timestamped Moments** | *Anytune* (local-only markers), *Overcast* (podcast clips), *Spotify* (no native music bookmarks). Pitfalls: tiny scrubber targets, cluttering album views, local-only lock-in. | **Built** (`TrackMomentsStore`): works across YouTube Music, Local, and Subsonic tracks; optional short note & lyric snippet; strictly bounded & opt-in. |
| **Named Queue Snapshots (Listening Sessions)** | *Plexamp* ("Save Queue as Playlist" pollutes permanent playlists), *Roon* (manual export), *Foobar2000* (plugins). Pitfalls: losing local/Subsonic tracks when exporting mixed queues. | **Built** (`QueueSnapshotStore`): saves mixed ephemeral queues + position + shuffle/repeat locally without creating permanent playlists. |
| **Waveform / Energy Heatmap Scrubber** | *SoundCloud*, YouTube "Most Replayed". Pitfalls: loudness-war brick walls, spoiling narrative arc on first listens, Fitts's Law miss-taps. | Deferred — better suited as an opt-in future visual layer after perceptual loudness profiling. |

---

## 3. What Was Built

- **`Sources/RushCore/Playback/TrackMomentsStore.swift`**: Bounded `actor` (`100` tracks × `24` moments, `160`-char control-stripped notes & lyric snippets), finite/non-negative timestamp validation, atomic `0700`/`0600` persistence excluded from backups (`isExcludedFromBackup = true`), `wipeAll()`.
- **`Sources/RushCore/Playback/QueueSnapshotStore.swift`**: Bounded `actor` (`20` sessions × `200` tracks, `80`-char sanitized name), clamped `currentIndex`/`positionSeconds`, atomic `0700`/`0600` persistence excluded from backups, `wipeAll()`.
- **`Sources/KresUI/State/AppState+Integrations.swift`**: Wired `TrackMomentsStore.shared.wipeAll()` and `QueueSnapshotStore.shared.wipeAll()` into `resetAllAppData()` so factory reset clears all saved moments and sessions.
- **`Tests/RushTests/MomentsAndSessionsTests.swift`**: Unit tests covering validation, sanitization, sorting, bounds/eviction, `0700`/`0600` permissions, `isExcludedFromBackup`, disk reload, and `wipeAll()`.

---

## 4. Security Audit Findings & Fixes

- Checked `SpotifyAuthManager.swift`, `HomeFeedCache.swift`, `PowerAndDataSaver.swift`, `AudioDeviceProfileManager.swift`, `ABLoopState.swift`, and `WebRemote/` (`index.html`, `tv.html`).
- **Finding fixed:** `resetAllAppData()` cleared caches/accounts/history but would have left any future saved moments/sessions on disk. Wired both `TrackMomentsStore.shared.wipeAll()` and `QueueSnapshotStore.shared.wipeAll()` exclusively into `resetAllAppData()` (preserving them across normal account/channel switches).
- **Verified clean:** Zero `UserDefaults` credential storage in `SpotifyAuthManager`, zero `innerHTML`/`eval` sinks in `WebRemote/`, `0700`/`0600` + `isExcludedFromBackup = true` enforced on both new stores with strict length/count bounds.

---

## 5. Verification Results

- **`swift test`**: **`604` passed / `0` failed**
  - `RushTests`: **463 tests in 72 suites passed** (including new `Track Moments & Queue Snapshots`)
  - `KresUITests`: **141 tests in 24 suites passed**
- **`cargo test --manifest-path rust/Cargo.toml --workspace`**: **`47` passed / `0` failed**
- **`cargo clippy --manifest-path rust/Cargo.toml --workspace --all-targets -- -D warnings`**: **clean (0 warnings)**
