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

---

## 7. Pass 2 Deep Audit, Hardening, Latency Fixes & Roadmap

**Commit:** `151d516` (local only, not pushed; unrelated concurrent workspace files were left untouched)  
**Roadmap:** [ROADMAP.md](ROADMAP.md)

### Bugs & Security Fixes
1. **`CoreAudioOutputMonitor` `deinit` deadlock & Sendable hygiene** ([CoreAudioOutputMonitor.swift](Sources/RushCore/Playback/CoreAudioOutputMonitor.swift)): Replaced unconditional `queue.sync` in `deinit` with `DispatchSpecificKey` check + async cleanup of captured blocks (`nonisolated(unsafe)` locals for Swift 6 `#SendableClosureCaptures` cleanliness).
2. **`TTMLParser` crash, nesting DoS & 2 MB copy fix** ([TTMLParser.swift](Sources/RushCore/Lyrics/TTMLParser.swift)): Guarded `parseTimestampMs` with `safeMs` (`isFinite && 0...86_400_000`) preventing `Int(_:)` traps on `NaN`/`Infinity`/huge values; capped `<span>` nesting depth at `32`; replaced `ttml.uppercased()` with case-insensitive `.range(of:)` (zero 2 MB copy).
3. **`DualDeckAudioEngine+ABLoop` end clamp** ([DualDeckAudioEngine+ABLoop.swift](Sources/RushCore/Playback/DualDeckAudioEngine+ABLoop.swift)): Clamped `setABLoopEnd` to `duration` when `duration > 0`.
4. **`DiscordIPCClient` artwork & URL hygiene** ([DiscordIPCClient.swift](Sources/RushCore/Integrations/DiscordIPCClient.swift)): Restricted `large_image` artwork URLs to `https` scheme and percent-encoded `track.id` in YouTube Music watch URLs.
5. **`ScrobbleService` atomic `0600` temp file & size cap** ([ScrobbleService.swift](Sources/RushCore/Integrations/ScrobbleService.swift)): Eliminated the post-write permission race window in `saveQueue()` by writing temp files with `0600` permissions before atomic replace, and capped `ensureQueueLoaded()` at `2 MB`.
6. **`kres-lyrics` Rust hardening** ([lib.rs](rust/crates/kres-lyrics/src/lib.rs)): Capped `sanitize_isrc` at 16 ASCII alphanumeric chars, rejected TTML payloads > `2 MB`, and capped `<span>` nesting depth at `32`.

### Performance & Latency Fixes
1. **`LyricsRepository` early-return latency win** ([LyricsRepository.swift](Sources/RushCore/Lyrics/LyricsRepository.swift)): Replaced `[await betterDoc, await lrcRedDoc, await simpMusicDoc, await lrclibDoc]` (which blocked on all 4 providers even after an early hit) with sequential priority awaits so the highest-priority hit returns immediately and cancels remaining lower-priority requests.
2. **`PlaylistFileImport` 5 MB allocation win** ([PlaylistFileImport.swift](Sources/RushCore/Import/PlaylistFileImport.swift)): Replaced `stripped.uppercased()` with case-insensitive `.range(of: "<!ENTITY")` when parsing Apple Music Library XML.

### Pass 2 Verification
- `cargo clippy --workspace --all-targets` & `cargo test --workspace`: **Passed** (0 errors, 0 failures).
- `swiftlint lint --strict` on `CoreAudioOutputMonitor.swift` & `DualDeckAudioEngine+ABLoop.swift`: **0 violations, 0 serious**.
- Full `swift test` run:
  - `RushTests`: **465 tests in 72 suites passed**.
  - `KresUITests`: **141 tests in 24 suites passed** (note: reflects concurrent workspace commits `edc608c`, `ad17657`).
- Targeted re-run after final `CoreAudioOutputMonitor.swift` Sendable cleanup: **15 tests in 3 suites passed** (`SecurityGuardTests`, `AudioDeviceProfileTests`, `ABLoopTests`).
