# KresMusic `sleepytoken` Engineering & Roadmap Research

**Date:** 2026-12-28
**Repo:** `/Users/mac/Documents/Projects/kres-pro-test` (`HEAD` `0d60a7d`, tag `v1.3.2`, MIT License)
**Platform:** macOS 26+, Apple Silicon (`aarch64-apple-darwin`), Swift 6.2 (`Package.swift:1`) + Rust edition 2024 (`rust/Cargo.toml:20`)
**Scope:** Primary-source audit of `Sources/RushCore/`, `Sources/KresUI/`, `rust/crates/`, `Tests/`, `Scripts/`, `.github/workflows/`, and docs to identify high-value, license-safe tasks suitable for unattended `sleepytoken` runs.

---

## 0. Current Baseline & Verification Surface

| Metric | Value | Source |
| --- | --- | --- |
| Latest commit / tag | `0d60a7d` (`v1.3.2`) — minimal Settings, Tools cleanup, Recognize proxy & Zen mode | `git log -n 20 --oneline` |
| Recent security/fix precedent | `bd41a9c` (`fix/sqlite-cve-2026-119375`), `579d9e7` (`@MainActor` on UI tests) | `git show --stat bd41a9c 579d9e7` |
| Swift code volume (`RushCore` + `KresUI`) | **48,742 lines** (`RushCore`: 65 files; `KresUI`: 99 files) | `wc -l`, `find` |
| Rust code volume (11 crates) | **4,547 lines** | `wc -l rust/crates/*/src/*.rs` |
| Swift unit/UI tests | **582** `func test` / `@Test` occurrences | `grep -rnE 'func test\|@Test' Tests/` |
| Rust unit tests | **45** (`kres-integrations` has **0**) | `grep -rnE '#\[test\]\|#\[tokio::test\]'` |
| `build/KresMusic.app` size | **38 MB** (`Rush` binary: 34 MB, `KresWidget.appex`: 1.5 MB, `Resources`: 2.8 MB incl. 1.3 MB `AppIcon.icns`) | `du -sh build/KresMusic.app*` |
| `libkres_ffi.a` / `libkres_ffi.dylib` | **51 MB** static archive / **5.8 MB** linked dylib | `ls -lh rust/target/aarch64-apple-darwin/release/libkres_ffi.*` |
| `build/KresMusic.dmg` | **13 MB** (`README.md:21` states `12 MB DMG · 35 MB Native App`) | `ls -lh build/KresMusic.dmg` |
| CI checks (`.github/workflows/ci.yml`) | Runs `build-rust.sh`, `swift test`, `bundle-app.sh`, `check-intents.sh`. **Does NOT run** `cargo test`, `cargo clippy`, `cargo deny`, `cargo audit`, or `swiftlint`. | `.github/workflows/ci.yml:1-38` |
| Locally installed verification tools | `cargo-deny`, `cargo-audit`, `swiftlint`, `cargo`, `swift` | `which cargo-deny cargo-audit swiftlint cargo swift` |

### License Guardrail (`rust/deny.toml`)

`rust/deny.toml:5-19` sets `confidence-threshold = 0.8` and strictly allows only permissive and file-scoped weak-copyleft licenses:
`MIT`, `Apache-2.0`, `Apache-2.0 WITH LLVM-exception`, `BSD-3-Clause`, `ISC`, `Unlicense`, `Zlib`, `0BSD`, `BSL-1.0`, `Unicode-3.0`, `CDLA-Permissive-2.0`, `MPL-2.0`.
**No GPL/AGPL code reuse or dependency additions are permitted.** Every `sleepytoken` task must pass `cargo deny check licenses`.

---

## 1. `Sources/RushCore/` & `Sources/KresUI/` Audit

### 1.1 Existing Architecture & Oversized Files

No `TODO`, `FIXME`, `HACK`, or `XXX` markers exist in `Sources/` or `rust/crates/`. However, several files far exceed `.swiftlint.yml:57-59` (`file_length` warning `400`, error `600`):

- `Sources/KresUI/State/AppState.swift` (**1,842 lines**)
- `Sources/RushCore/Playback/DualDeckAudioEngine.swift` (**1,654 lines**)
- `Sources/KresUI/Shared/Settings/SettingsPages.swift` (**1,574 lines**)
- `Sources/KresUI/Shared/RootSplitView.swift` (**1,454 lines**)
- `Sources/KresUI/Shared/Player/FloatingGlassPlayerBar.swift` (**1,330 lines**)
- `Sources/KresUI/Shared/Settings/HowToUsePage.swift` (**1,200 lines**)
- `Sources/KresUI/Shared/Player/ImmersiveNowPlayingView.swift` (**1,090 lines**)
- `Sources/KresUI/Mac/NotchPlayerWindow.swift` (**1,082 lines**)
- `Sources/KresUI/Mac/QuickSearchOverlay.swift` (**1,070 lines**)
- `Sources/RushCore/Playback/AudioDSPProcessor.swift` (**1,056 lines**)
- Also >600 lines: `RemoteControlServer.swift` (956), `YouTubeAuthManager.swift` (938), `InnerTubeParser.swift` (880), `LibraryAndPlaylistView.swift` (867), `PartyView.swift` (800), `WordSyncedLyricsView.swift` (775), `RustGlassEngine.swift` (771), `YouTubeLoginSheet.swift` (754), `RangeProxyServer.swift` (737), `MacGestures.swift` (681), `SettingsView.swift` (638).

### 1.2 Swift 6 Concurrency, Force-Unwraps & Proxy Hygiene

- **Zero** `try!` or `as!` occurrences across `Sources/RushCore` and `Sources/KresUI`.
- **14** `@unchecked Sendable` declarations (mostly justified RT-audio/C-pointer/lock/`NSCache`/FFI bridges):
  - `Sources/RushCore/Karaoke/VoiceListener.swift:6,9,100`
  - `Sources/RushCore/Playback/AudioDSPProcessor.swift:185,191,566,632`
  - `Sources/RushCore/Integrations/DiscordIPCClient.swift:14`
  - `Sources/RushCore/Playback/RangeProxyServer.swift:79`
  - `Sources/RushCore/Sound/PitchShifter.swift:6`
  - `Sources/RushCore/Sound/SoundRing.swift:26`
  - `Sources/RushCore/Sound/ScratchPlayer.swift:8`
  - `Sources/KresUI/Shared/Components/ImageCache.swift:5`
  - `Sources/KresUI/State/RustCoreBridge.swift:7`
- **1** `nonisolated(unsafe)` declaration: `Sources/KresUI/Shared/Player/WordSyncedLyricsView.swift:66`.
- **9** `DispatchQueue.main.async*` calls (legacy GCD instead of `Task { @MainActor in ... }`): 6 in `Sources/KresUI/Mac/QuickSearchOverlay.swift:383,392,419,440,445,450`, plus `ImmersiveNowPlayingView.swift:653`, `RushApp.swift:249`, `PartyStageWindow.swift:69`.
- **Proxy bypass bug:** `Sources/RushCore/Sound/SongRecognizer.swift:351` calls `URLSession.shared.data(for: request)` directly — the **only** `URLSession.shared` usage in `Sources/`. Every other network call uses `ProxiedSession`.
- **Force-unwrapped `URL`/`URLComponents` literals:** `SpotifyCatalog.swift:93` (`URL(string: address)!` — non-literal!), `AppleMusicCatalog.swift:105`, `MovingCover.swift:14,112`, `UpdateChecker.swift:20`, `ScrobbleService.swift:7-8`, `SupportPage.swift:11-13`, `FirstLaunchTermsSheet.swift:11-13`, `YouTubeLoginSheet.swift:690`, `SupportLinks.swift:10,13,16`.
- **Credentials storage note:** `Sources/RushCore/Auth/KeychainStore.swift:4-8` stores owner-only `0600` files in `~/Library/Application Support/KresMusic/credentials/` rather than macOS Keychain (intentionally documented to avoid CDHash password prompts on ad-hoc DMGs). `RustCoreBridge.swift:113-116` only attaches `network.proxy.password` when `settings?.username != nil`.

### 1.3 Direct Test Gaps in `Sources/RushCore/`

Types with **0 references** anywhere under `Tests/`:
- `PlaybackNotificationService` (`Sources/RushCore/Integrations/PlaybackNotificationService.swift`, 139 lines)
- `VoiceListener` (`Sources/RushCore/Karaoke/VoiceListener.swift`, 119 lines)
- `YouTubeProtocol` (`Sources/RushCore/Auth/YouTubeProtocol.swift`, 305 lines)
- `HeadphoneCorrection` (`Sources/RushCore/Sound/HeadphoneCorrection.swift`, 55 lines)
- `PitchShifter` (`Sources/RushCore/Sound/PitchShifter.swift`, 63 lines)
- `ScratchPlayer` (`Sources/RushCore/Sound/ScratchPlayer.swift`, 54 lines)
- `HangulReading` (`Sources/RushCore/Lyrics/HangulReading.swift`, 130 lines — note: may be exercised indirectly by `LyricReadingTests`)
- `NowPlayingBridge` (`Sources/RushCore/Playback/NowPlayingBridge.swift`, 275 lines — zero filename/type references)
*(Note: `DolbyAtmosSupport` IS tested via `LiveAudioFormat` [15 refs] and `DolbyAtmosMode` [4 refs] in `DolbyAtmosTests.swift`.)*

### 1.4 Dead / Unwired Swift↔Rust Bridge Surface

`Sources/KresUI/State/RustCoreBridge.swift` is the sole Swift↔Rust entrypoint. Cross-checking `Sources/KresUI/`:
- **Actively called from UI:** `setSleepTimerSelection`, `tickSleepTimerValues`, `sleepTimerOnTrackEnded`, `listLocalTracksAsync`, `scanLocalFolderAsync`, `listDownloadsAsync`, `deleteDownloadAsync`, `computeReplayAsync`, `recentPlaysAsync`, `clearHistoryAsync`, `recordPlayAsync`, `translateLyrics`.
- **Wrapped in `RustCoreBridge.swift` but NOT called anywhere in `Sources/KresUI/`:**
  - `fetchLyrics` (`RustCoreBridge.swift:210`) — app calls Swift `LyricsRepository.shared.fetchLyrics` (`AppState.swift:1591`)
  - `resolveCanvas` (`RustCoreBridge.swift:239`)
  - `submitListenBrainz` (`RustCoreBridge.swift:342`) — app uses Swift `ScrobbleService`
- **Exported by `kres-ffi` but NOT even wrapped in `RustCoreBridge.swift`:**
  - `download_track` (`rust/crates/kres-ffi/src/lib.rs:475`)
  - `search_songs` (`rust/crates/kres-ffi/src/lib.rs:668`)

---

## 2. `rust/crates/` Crate-by-Crate Status

**Panic/safety scan:** Across all 11 crates, there are **0** non-test `.unwrap()`, `.expect()`, `panic!()`, `unreachable!()`, `todo!()`, or `unimplemented!()` calls, and **0** `unsafe` blocks. (All `.unwrap()` hits are inside `#[cfg(test)]` or `benches/perf_bench.rs`.)

| Crate | Lines | Tests | What It Implements | Rough Edges / Gaps |
| --- | ---: | ---: | --- | --- |
| `kres-domain` | 171 | 3 | `CoreError`, `ProxyProtocol`, `ProxyConfig` (strict validation + redacted `Debug`), `ProxyTestResult`, `SecretStore` trait | Clean & minimal. |
| `kres-net` | 253 | 8 | Fail-closed `NetworkClient` (`reqwest` HTTP/SOCKS5, pool eviction on proxy switch, `test_proxy`) | **Stale User-Agent** `"KresMusic/1.2 (macOS; arm64)"` (`lib.rs:133`). **`source_overrides`** HashMap (`lib.rs:16-17`) has setters but is never consulted by `client()`. |
| `kres-store` | 852 | 6 | SQLite WAL store (v2 schema), dedicated RO connection, `downloads`, `watched_folders`, `local_tracks`, `play_events`, `app_settings`, `secure_delete` history wipe | **3 dead tables** created in migration v1 with zero CRUD methods: `lyrics_cache`, `lyrics_translations`, `canvas_cache` (`lib.rs:193-216`). `watched_folders.bookmark_data` (`lib.rs:163`) is unused. |
| `kres-lyrics` | 878 | 7 | Concurrent 4-provider waterfall (`BetterLyrics`, `lrc.red`, `SimpMusic`, `LRCLIB`), LRC/TTML parsers, batched Google web translation | **`lrc.red` contract mismatch** with Swift (`lib.rs:410` hits `/api/lyrics` expecting JSON `{ synced }`, while Swift hits `/search.json` → `/s/{ISRC}.ttml`). `parse_simple_ttml` (`lib.rs:475`) ignores `ttm:role="x-bg"` & `x-translation`/`x-roman` & duet alignment. No title cleanup regexes, no YT Music fallback, uncalled by Swift. |
| `kres-canvas` | 95 | 2 | `CanvasResolver` querying iTunes `entity=song` for `.m4v`/`.mp4` `previewUrl` | iTunes song previews are almost always `.m4a` audio, not animated video covers. Uncalled by Swift. |
| `kres-library` | 377 | 5 | Streaming `.part` atomic downloader (`download_track`), `delete_download`, iterative symlink-safe `scan_local_folder` with `mtime` diff | **No audio tag/metadata reader:** `album`, `duration_ms`, `sample_rate`, `bit_depth`, `artwork_hash` are always `None` (`lib.rs:197-205`); uses filename stem as title and parent dir as artist (`lib.rs:180-188`). No file watcher. |
| `kres-stats` | 274 | 3 | `StatsService::record_play` (≥30s or completed, Private Session aware) & streaming `compute_replay` | Solid streaming aggregation with Unicode case-folding. |
| `kres-innertube` | 406 | 2 | `WEB_REMIX` song search + zero-DOM typed JSON parser (`extract_tracks_from_search_bytes`) | **Stale `client_version`** `"1.20250101.01.00"` (`lib.rs:173`). Retains older DOM-allocating `extract_tracks_from_search` alongside typed parser. Uncalled by Swift. |
| `kres-audio` | 287 | 6 | `SleepTimer`, SIMD-friendly `SilenceDetector`, `peaking_eq_coeffs`, `lufs_normalization_gain`, `AudioTelemetry` | Only `SleepTimer` is exposed via `kres-ffi`; the rest duplicate Swift implementations (`SilenceSkipper.swift`, `AudioDSPProcessor.swift`). |
| `kres-integrations` | 68 | **0** | `ListenBrainzClient::submit_listen` (`single` only) | **0 unit tests.** Contradicts `docs/ARCHITECTURE.md:40` (claims Discord + scrobbling + remote control). No `playing_now`, no retry queue, no Last.fm. |
| `kres-ffi` | 886 | 3 | UniFFI bridge (`KresCoreHandle`), Tokio 2-worker/4-blocking runtime, `perf_bench.rs` | **Fail-open on startup:** `load_proxy_config_non_secret().unwrap_or_default()` and `.or_else(\|_\| NetworkClient::new(ProxyConfig::disabled()))` (`lib.rs:288-291`) contradict `kres-net`'s fail-closed guarantee. Uses synchronous `rt.block_on(...)` across FFI boundary. |

### Cargo Release Profile & Bundle Size Opportunities

Current `rust/Cargo.toml:32-36`:
```toml
[profile.release]
opt-level = 3
lto = "thin"
codegen-units = 1
panic = "unwind"
strip = "debuginfo"
```
- `libkres_ffi.a` is **51 MB** (pre-dead-strip static archive), `libkres_ffi.dylib` is **5.8 MB**, and final `Rush` binary is **34 MB** (`KresMusic.dmg`: **13 MB**).
- Candidate benchmarked experiments: `lto = "fat"` + `strip = "symbols"`, `opt-level = "s"`/`"z"` for non-DSP crates vs `3` for `kres-audio`/`kres-innertube`/`kres-stats`, and auditing `tokio`/`reqwest` features.

---

## 3. Audio & Playback Gaps

| Area | Current State (Verified) | Gap / Opportunity |
| --- | --- | --- |
| **Live Format Inspection Bug** | `DualDeckAudioEngine.swift:318-323` sets `liveAudioFormat` & `liveSampleRateHz` inside `makePlayerItem()`. | `prepareStandbyNextIfNeeded()` (`:1180`) calls `makePlayerItem()` for the *next* track, **overwriting the active track's codec/Atmos badge & sample rate** before promotion! Return `(item, format)` and commit only when promoted/active. |
| **Gapless Playback** | `crossfadeSeconds == 0` uses dual-`AVPlayer` preroll (`standbyDeck.preroll`) and swaps in `promoteStandbyToActive` (`DualDeckAudioEngine.swift:1271`). | Not sample-accurate `AVQueuePlayer` scheduling; tiny handoff gap possible on album transitions. |
| **ReplayGain / LUFS** | YouTube `loudnessDb` relative to `-14 LUFS`, clamped `[0.25, 1.15]` (`DualDeckAudioEngine.swift:17-21`). Rust `lufs_normalization_gain` exists (`kres-audio/src/lib.rs:201`). | No ReplayGain tag reading or EBU R128/LUFS measurement for local FLAC/ALAC/MP3 or Subsonic tracks. |
| **HLS + DSP Tap** | `DualDeckAudioEngine.swift:314` attaches `MTAudioProcessingTap` only when `!asset.isHLS && !passthrough`. | EQ, AutoEq, Vocal Reducer, Key Shift, and SoundRing visualizer silently disable on HLS streams. |
| **Skip Silence** | Swift `SilenceSkipper.swift:34` uses a scalar loop; Rust `kres_audio::SilenceDetector` has SIMD-friendly 4-lane unrolled loop (`kres-audio/src/lib.rs:108-127`). | Swift version can switch to Accelerate `vDSP_svesq` or consolidate logic with Rust. |
| **SponsorBlock / Segments** | **0** references in `Sources/` or `rust/crates/`. | Clean optional feature (permissive API client, skip music_offtopic/intro/outro). |
| **Now Playing / MediaRemote** | `NowPlayingBridge.swift:36-78` uses public `MPNowPlayingInfoCenter` + `MPRemoteCommandCenter`. | Missing `likeCommand`, `skipForwardCommand`/`skipBackwardCommand`, `changeRepeatModeCommand`, `changeShuffleModeCommand`, `changePlaybackRateCommand`. |
| **Local Library** | `kres-library` indexes file paths only (`mtime` diff), guessing title/artist from filename/parent folder (`kres-library/src/lib.rs:180-205`). | Needs permissive tag parser (`lofty` MIT/Apache-2.0 — verify via `cargo deny`) + macOS `FSEvents` watcher + `bookmark_data` security-scoped bookmarks. |
| **AutoEq** | `HeadphoneCorrection.swift` embeds 10-band AutoEq profiles (MIT). | Zero direct unit tests (`0 refs` in `Tests/`). |
| **AirPlay / Cast** | AirPlay works via `AVRoutePickerView` (`AirPlayRoutePickerView.swift`). | No Chromecast / Google Cast support (**0** references in `Sources/`). |
| **Dolby Atmos** | Native `AVAudioSpatializationFormats` passthrough + `LiveAudioFormat` inspection (`DolbyAtmosSupport.swift`), tested in `DolbyAtmosTests.swift`. | Fix standby overwrite bug above; verify Atmos badge updates on track swap. |

---

## 4. Integrations, Import, Lyrics & Subsonic Gaps

- **Spotify Import (`Sources/RushCore/Import/SpotifyCatalog.swift`):** 100-track cap on public embed scraper (`:48`), force-unwrap `URL(string: address)!` (`:93`), no CSV / M3U / JSON import fallback.
- **Apple Music Import (`Sources/RushCore/Import/AppleMusicCatalog.swift`):** `limit=200` (`:107`), HTML `<script id="serialized-server-data">` scraping fragility (`:129-135`), force-unwraps at `:105,115`.
- **Lyrics (`Sources/RushCore/Lyrics/LyricsRepository.swift` vs `rust/crates/kres-lyrics/src/lib.rs`):** Swift lacks SimpMusic, lacks LRCLIB `/api/search` fallback, caches only 128 in memory (unused SQLite `lyrics_cache`), stale UA `Rush/1.0`. Rust hits wrong `lrc.red` endpoint and lacks `x-bg`/`x-translation`/`x-roman`/duet alignment.
- **Subsonic / Navidrome Beta (`Sources/RushCore/Subsonic/SubsonicClient.swift`):** Single server only, missing `star`/`unstar`, `scrobble`, `getArtists`/`getArtist`, `getGenres`, `getLyricsBySongId`, `createPlaylist`/`savePlaylist`, `getAlbumList2` hardcoded `type=newest, size=24`, unused `maxBitRate`, in-memory `SubsonicFiles` registry.
- **Scrobbling (`ScrobbleService.swift` & `kres-integrations`):** Silent failures (`_ = try?`), no offline retry queue; Rust `kres-integrations` has 0 tests.
- **Song Recognition (`SongRecognizer.swift` + `workers/recognize-proxy/src/index.js`):** Proxy bypass (`URLSession.shared` at `SongRecognizer.swift:351`).

---

## 5. Design / Accessibility / UX Polish & Doc Drift

- **Accessibility coverage:** `32 / 99` `KresUI` Swift files contain `accessibilityLabel` or `accessibilityHint`.
- **Reduce Motion:** `44` `accessibilityReduceMotion` checks across `KresUI`.
- **Dynamic Type:** **219** hardcoded `.font(.system(size: ...))` calls across `KresUI`.
- **Documentation drift:** `README.md:21` states `12 MB DMG · 35 MB Native App` vs actual `13 MB DMG · 38 MB App`; `docs/ARCHITECTURE.md:40` overstates `kres-integrations`.

---

## 6. Recommended Unattended `sleepytoken` Task Backlog

### Tier 1 — Surgical Bug Fixes & Security/CI Hygiene
1. Fix `liveAudioFormat` / `liveSampleRateHz` overwrite during standby prefetch (`DualDeckAudioEngine.swift:318-323, 1180`) + regression test.
2. Route `SongRecognizer` remote requests through `ProxiedSession.shared` (`SongRecognizer.swift:351`).
3. Add Rust & lint gates to `.github/workflows/ci.yml` (`cargo test`, `cargo clippy -- -D warnings`, `cargo deny check licenses`, `cargo audit`, optional `swiftlint`).
4. Fix `kres-ffi` startup fail-open proxy bug (`rust/crates/kres-ffi/src/lib.rs:288-291`).
5. Update stale client identifiers (`Rush/1.0`, `KresMusic/1.2`, `1.20250101.01.00`) + replace `SpotifyCatalog.swift:93` and `AppleMusicCatalog.swift:105,115` force-unwraps.
6. Align Rust `kres-lyrics` with Swift `lrc.red` TTML API & `x-bg` spans (`rust/crates/kres-lyrics/src/lib.rs:410,475`).

### Tier 2 — Focused Test Coverage & Small Cleanups
7. Add unit tests for `kres-integrations` (currently 0 tests).
8. Add RushCore tests for `HeadphoneCorrection`, `PlaybackNotificationService`, `YouTubeProtocol`, `PitchShifter`.
9. Wire `kres-store` `lyrics_cache` CRUD methods (existing schema at `kres-store/src/lib.rs:193-216`).
10. Remove or wire dead `kres-net::source_overrides` and `kres-innertube::extract_tracks_from_search`.
11. Convert `DispatchQueue.main.async*` in `QuickSearchOverlay.swift` (6 sites) to `Task { @MainActor in ... }`.
12. Optimize `SilenceSkipper.swift:34` with Accelerate `vDSP_svesq`.
13. Sync doc drift in `docs/ARCHITECTURE.md:40` and `README.md:21`.

### Tier 3 — High-Value Feature Slices
14. Offline scrobble retry queue (`ScrobbleService.swift` + SQLite).
15. LRCLIB `/api/search` fallback + SimpMusic provider in Swift `LyricsRepository.swift`.
16. Expand `NowPlayingBridge.swift` remote commands (`likeCommand`, skip ±15s, repeat/shuffle/rate).
17. Subsonic Beta Phase 2 (`star`/`unstar`, `scrobble`, `getLyricsBySongId`, `maxBitRate`, pagination/sort).
18. Local library tag extraction in `kres-library` using `lofty` (MIT/Apache-2.0 — verify via `cargo deny`).
19. Benchmark Cargo release profile (`lto = "fat"`, `strip = "symbols"`).
20. Accessibility pass (`FloatingGlassPlayerBar`, `MiniPlayerPanel`, `NotchPlayerWindow`, `AudioLabsSheet`).
21. CSV / M3U playlist import (`Sources/RushCore/Import/`).
