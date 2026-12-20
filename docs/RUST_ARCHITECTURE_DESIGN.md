# KresMusic Rust Core & BitChord-1.11 Feature Architecture Design

> **Status:** Approved Design Specification (Clean-Room MIT)  
> **Target Platform:** macOS 26+ (Apple Silicon `arm64`) first, platform-agnostic Rust core  
> **UI Standard:** Native SwiftUI macOS 26+ Apple Liquid Glass (`glassEffect`) + Apple HIG

---

## 1. Architectural Decisions Summary

| Area | Decision |
| --- | --- |
| **Core vs. UI Split** | **Rust Core (`rust/` Cargo workspace) + Thin Native SwiftUI Shell (`Sources/Rush`)** bridged via **UniFFI**. Keeps true hardware-accelerated macOS 26+ `glassEffect`, AirPlay 2 (`AVRoutePickerView`), `MediaPlayer` Now Playing, and native macOS menus. |
| **Audio & DSP Engine** | **Pure-Rust audio pipeline** (`symphonia` decoding + custom Rust dual-deck DSP + `cpal`/CoreAudio output). Unlocks FLAC/ALAC, Skip Silence, live Stats for Nerds telemetry, and future Bit-Perfect CoreAudio hog mode & Automix. |
| **Feature Rollout** | **Phase 1 first** (Sleep Timer, Skip Silence, Expanded Lyrics + Translation, Offline Downloads & Local Library, Stats for Nerds & Replay, Animated Album Canvas, HTTP/SOCKS5 Proxy) with **Phase 2 extension traits** baked in from day one. |
| **Platform Portability** | Platform-agnostic `kres-*` crates isolating OS dependencies (`SecretStore`, `AudioOutput`, `PlatformPaths`) behind traits; macOS is the first target. |
| **Licensing** | **Clean-room MIT implementation.** `BitChord-1.11` (GPLv3) is used strictly as a feature/UX reference; zero GPLv3 code is copied or translated line-by-line. |
| **Persistence** | Embedded **SQLite (`rusqlite`, WAL mode, versioned migrations)** in `~/Library/Application Support/KresMusic/` + **macOS Keychain** via `SecretStore` trait for secrets. |
| **Migration Strategy** | **Incremental strangler pattern** — KresMusic stays buildable and playable at every milestone. |
| **Build Pipeline** | `Scripts/build-rust.sh` compiles `kres-ffi` (`aarch64-apple-darwin`) → `KresCoreFFI.xcframework` + UniFFI Swift bindings, linked via `.binaryTarget` in `Package.swift` and orchestrated by `Scripts/bundle-app.sh`. |

---

## 2. High-Level System Architecture

```mermaid
flowchart TB
    subgraph SwiftShell["Thin Native macOS 26+ SwiftUI Shell (Sources/Rush)"]
        UI["Liquid Glass UI\n(RootSplitView, FloatingGlassPlayerBar,\nImmersiveNowPlayingView, AudioLabsSheet, Settings)"]
        MacOS["macOS Integrations\n(AirPlayRoutePickerView, MPNowPlayingInfoCenter,\nKeychainSecretStore, Global Shortcuts, Notifications)"]
        AppState["SwiftUI @Observable AppState\n(Subscribes to Rust Event Stream)"]
    end

    subgraph Bridge["UniFFI Bridge (KresCoreFFI.xcframework)"]
        FFI["kres-ffi\n(Async Commands + Push Event Callback + Sendable DTOs)"]
    end

    subgraph RustWorkspace["Platform-Agnostic Rust Workspace (rust/)"]
        Domain["kres-domain\n(Models & Extension Traits)"]
        Net["kres-net\n(reqwest + HTTP/SOCKS5 Proxy)"]
        Store["kres-store\n(SQLite WAL + Migrations + Backup)"]
        Audio["kres-audio\n(symphonia + Dual-Deck DSP + Skip Silence +\nSleep Timer + Telemetry + cpal/CoreAudio)"]
        IT["kres-innertube\n(InnerTube + Stream Resolver + Range Cache)"]
        Lyrics["kres-lyrics\n(11+ Providers + TTML/LRC + Translation)"]
        Canvas["kres-canvas\n(Apple Music / Community Motion Art + Cache)"]
        Lib["kres-library\n(Offline Downloads + lofty Tagging + notify Watcher)"]
        Stats["kres-stats\n(Listening Recorder + Replay Aggregations)"]
        Integ["kres-integrations\n(Discord IPC + Scrobble + Web Remote :26369)"]
    end

    UI --> AppState
    MacOS --> AppState
    AppState <--> FFI
    FFI --> Audio & IT & Lyrics & Canvas & Lib & Stats & Integ
    Audio & IT & Lyrics & Canvas & Lib & Stats & Integ --> Domain
    IT & Lyrics & Canvas & Lib & Integ --> Net
    Lyrics & Canvas & Lib & Stats --> Store
```

---

## 3. Cargo Workspace Layout (`rust/`)

```text
rust/
├── Cargo.toml                 # Workspace root (edition = "2024", resolver = "3")
└── crates/
    ├── kres-domain/           # Core models (Track, Playlist, LyricLine, AudioStats) & OS/Feature traits
    ├── kres-net/              # Shared reqwest client, HTTP/SOCKS5 proxy router, pool eviction
    ├── kres-store/            # SQLite (rusqlite, bundled) WAL pool, migrations, JSON/ZIP backup
    ├── kres-audio/            # symphonia, rubato, biquad EQ, LUFS, crossfade, skip silence, sleep timer, cpal
    ├── kres-innertube/        # InnerTube API, IOS/VISIONOS stream resolution, cipher solver, range buffer
    ├── kres-lyrics/           # Multi-provider waterfall, TTML/LRC parser, on-demand TranslationProvider
    ├── kres-canvas/           # Zero-login animated album canvas resolver & local disk cache
    ├── kres-library/          # Offline downloader, lofty metadata/lyrics tagger, notify local folder watcher
    ├── kres-stats/            # Play event recorder, Replay/Wrapped bucket math
    ├── kres-integrations/     # Discord IPC socket, Last.fm/ListenBrainz scrobbling, axum Web Remote
    └── kres-ffi/              # UniFFI exports (staticlib -> KresCoreFFI.xcframework + Swift bindings)
```

### Core Platform & Phase 2 Extension Traits (`kres-domain`)

Defining these traits in `kres-domain` keeps the core cross-platform and ready for Phase 2 without refactoring:

```rust
pub trait SecretStore: Send + Sync {
    fn get(&self, key: &str) -> Result<Option<String>, CoreError>;
    fn set(&self, key: &str, value: &str) -> Result<(), CoreError>;
    fn delete(&self, key: &str) -> Result<(), CoreError>;
}

#[async_trait]
pub trait LyricsProvider: Send + Sync {
    fn name(&self) -> &'static str;
    async fn fetch(&self, query: &LyricsQuery) -> Result<Option<LyricsDocument>, CoreError>;
}

#[async_trait]
pub trait TranslationProvider: Send + Sync {
    fn name(&self) -> &'static str;
    async fn translate(&self, batch: &[String], target_lang: &str) -> Result<TranslationResult, CoreError>;
}

#[async_trait]
pub trait CanvasProvider: Send + Sync {
    fn name(&self) -> &'static str;
    async fn resolve(&self, track: &Track) -> Result<Option<CanvasAsset>, CoreError>;
}

/// Phase 2 extension points (defined now, implemented later)
#[async_trait]
pub trait MediaSource: Send + Sync { /* Pluggable Lossless / Spotify / SMB / WebDAV */ }
pub trait AudioEffectNode: Send + Sync { /* Karaoke vocal attenuation, Automix tempo/beat-match */ }
pub trait AudioOutputBackend: Send + Sync { /* Standard cpal/CoreAudio vs Phase 2 CoreAudio Hog Mode */ }
```

---

## 4. Clean-Room Feature Blueprint (`BitChord-1.11` → Rust)

### Phase 1 (Initial Implementation)

| Feature | Rust Crate | Key Crates / Implementation Design |
| --- | --- | --- |
| **Sleep Timer** | `kres-audio` | `SleepTimerMode::{Off, Duration(u64), EndOfTrack}`. Runs on the audio/control scheduler with a smooth 3-second linear/equal-power fade-out before pausing. Emits remaining-seconds ticks over the UniFFI event stream. |
| **Skip Silence** | `kres-audio` | Real-time sliding-window RMS energy detector in the DSP chain (configurable threshold, e.g. `-42 dBFS`, minimum silence window `250 ms`). Speeds through/drops dead-air frames without audible clicks using short 5 ms Hann crossfades. |
| **Expanded Lyrics Waterfall** | `kres-lyrics` | Clean-room async waterfall with cancellation & per-provider timeouts: `Embedded (lofty)` → `BetterLyrics` → `lrc.red` → `BiniLyrics` → `LyricsPlus (YouLyPlus)` → `SimpMusic` → `Unison` → `Megalobiz` → `KuGou` → `LRCLIB` → `Genius` → `YouTube Music`. Normalizes TTML (word/syllable), enhanced LRC, synced LRC, and plain text into one `LyricsDocument` model. |
| **On-Demand Lyrics Translation** | `kres-lyrics` | Default zero-key HTTPS `TranslationProvider` (`sl=auto` → target locale). Batches non-empty lyric slots with private-use delimiters (≤3,500 chars, max 2 concurrent requests, 12s deadline). Preserves `time_ms`, `end_ms`, background vocals, and projects source character progress onto translated lines so word-sweep pacing stays natural. Cached in SQLite. |
| **Offline Downloads** | `kres-library` | Concurrent resumable downloader (`tokio` + `kres-net`) saving native streams (`m4a`/`opus`/`flac`) into a user-chosen directory. Uses **`lofty`** to embed title, artist, album, cover art, and synced lyrics (`SYLT`/`©lyr`) directly into the file, tracked in SQLite. |
| **Local Music Library** | `kres-library` | User-added folder list scanned with `walkdir` + **`lofty`** (supports FLAC, ALAC, M4A, MP3, Ogg/Opus, WAV) and kept live via **`notify`** filesystem watcher. Indexed in SQLite and unified with YouTube tracks via `TrackSource::{YouTube, LocalFile, Downloaded}`. |
| **Stats for Nerds** | `kres-audio` | Lock-free atomic snapshot (`AudioTelemetry`) updated by the decoder/output thread: container, codec, sample rate (Hz), bit depth, bitrate (kbps), channel layout, output device name & rate, buffer health (ms), LUFS gain applied, and active stream source/proxy route. |
| **Replay / Listening Stats** | `kres-stats` | Records qualified plays (e.g., ≥30s or ≥50% listened, respecting Private Session) into SQLite `play_events`. Precomputes top tracks, top artists, total listening minutes, streaks, and monthly/yearly buckets. |
| **Animated Album Canvas** | `kres-canvas` | Zero-login waterfall (`AppleMusicCanvas` → `CommunityCanvas`) returning looping MP4/HLS URLs, cached on disk with LRU eviction (e.g., 250 MB cap). |
| **HTTP / SOCKS5 Proxy** | `kres-net` | Single shared `reqwest::Client` factory with `ProxyConfig::{Direct, Http, Socks5}` and optional Basic/SOCKS5 credentials stored in `SecretStore` (redacted from `Debug`/`Display`). **Fail-closed** when enabled with an invalid host/port. Changing proxy settings rebuilds the client and drops pooled connections. Supports per-source route overrides for Phase 2 addons. |

### Phase 2 (Deferred — Ready via Traits)
- **Automix (Beat-Matching & Tempo Stretching)** — `AudioEffectNode` + offline BPM/beat-grid analyzer.
- **Karaoke Vocal Attenuation** — `AudioEffectNode` (mid-side subtraction or ONNX stem separation via `ort`).
- **Bit-Perfect CoreAudio Hog Mode & DSD** — `AudioOutputBackend` using CoreAudio `kAudioDevicePropertyHogMode` + native sample-rate switching.
- **Pluggable Sources, Spotify, SMB/WebDAV, Listen Together** — `MediaSource` implementations and WebSocket party sync client.

---

## 5. Pure-Rust Audio & DSP Pipeline (`kres-audio`)

```mermaid
flowchart LR
    Src["Stream / Local File\n(RangeCache / File)"] --> Dec["Deck A / Deck B\nsymphonia Decoder"]
    Dec --> Resamp["rubato Resampler\n(to Device Rate)"]
    Resamp --> Sil["Skip Silence\n(RMS Gate)"]
    Sil --> Mix["Dual-Deck Equal-Power\nCrossfade (0–12s)"]
    Mix --> DSP["Audio Labs DSP\n10-Band Biquad EQ · Vibrant Bass\nintelliGainComp · -14 LUFS\nSpatial / Custom .wav IR\n0.5x–2.0x Time-Stretch"]
    DSP --> Fade["Sleep Timer\n3s Fade-Out"]
    Fade --> Ring["Lock-Free RingBuffer\n(ringbuf)"]
    Ring --> Out["cpal / CoreAudio\n(Follows macOS Default / AirPlay 2)"]
    Dec -.-> Tel["AudioTelemetry\n(Stats for Nerds)"]
```

- **Real-time safety:** The `cpal` audio callback never allocates, locks mutexes, or touches disk/network; it only reads PCM frames from a `ringbuf` SPSC ring buffer.
- **AirPlay 2 compatibility:** On macOS, `AVRoutePickerView` routes the system output device. `kres-audio` listens for CoreAudio default-output-device change notifications and seamlessly rebuilds the `cpal` output stream on the new device without dropping playback position.

---

## 6. SQLite Schema Overview (`kres-store`)

Stored at `~/Library/Application Support/KresMusic/kres.db` (`PRAGMA journal_mode = WAL; PRAGMA foreign_keys = ON;`):

- `schema_migrations(version INTEGER PRIMARY KEY, applied_at INTEGER)`
- `downloads(track_id TEXT PRIMARY KEY, title TEXT, artists_json TEXT, album TEXT, file_path TEXT, codec TEXT, bitrate_kbps INTEGER, size_bytes INTEGER, status TEXT, downloaded_at INTEGER)`
- `watched_folders(id INTEGER PRIMARY KEY, path TEXT UNIQUE, bookmark_data BLOB, last_scan_at INTEGER)`
- `local_tracks(id TEXT PRIMARY KEY, folder_id INTEGER, file_path TEXT UNIQUE, mtime INTEGER, title TEXT, artist TEXT, album TEXT, duration_ms INTEGER, codec TEXT, sample_rate INTEGER, bit_depth INTEGER, artwork_hash TEXT)`
- `play_events(id INTEGER PRIMARY KEY, track_id TEXT, source TEXT, title TEXT, artist TEXT, album TEXT, started_at INTEGER, listened_ms INTEGER, completed INTEGER)`
- `lyrics_cache(cache_key TEXT PRIMARY KEY, provider TEXT, format TEXT, payload TEXT, fetched_at INTEGER)`
- `lyrics_translations(cache_key TEXT, target_lang TEXT, source_lang TEXT, payload TEXT, translated_at INTEGER, PRIMARY KEY (cache_key, target_lang))`
- `canvas_cache(track_key TEXT PRIMARY KEY, provider TEXT, local_path TEXT, updated_at INTEGER)`
- `app_settings(key TEXT PRIMARY KEY, value_json TEXT)` (non-secret settings; credentials live exclusively in `SecretStore` / macOS Keychain)

---

## 7. macOS 26+ Apple Liquid Glass & HIG UI Specification

All new SwiftUI views in `Sources/Rush` follow `apple-liquid-glass` and `apple-design` (macOS 26+ HIG):

### Non-Negotiable Rules Applied
1. **Two-layer separation (`liquid-glass.md`):** Liquid Glass (`glassEffect`) is used **only on the functional/chrome layer** (floating player bar, toolbars, sidebar, popovers, sheets). Content cards (Downloads list, Local Library rows, Replay stat cards) use **opaque grouped surfaces** with real elevation—never frosted glass.
2. **Color rationing:** Maximum **one tinted primary action per bar**. Emphasis goes on the button background (except selected sidebar/tab items, where the icon and label carry the accent).
3. **Typography & contrast:** macOS type scale (Body `13pt`, minimum `10pt`; no Ultralight/Thin/Light weights; sentence-case section headers; `4.5:1` contrast up to `17pt`, `3:1` at `18pt+` or bold).
4. **Hairlines & hit targets:** `0.5pt` hairlines inset past leading thumbnails; comfortable macOS click targets (`≥28×28pt` default, `≥20×20pt` minimum) with explicit hover and press states.
5. **Accessibility fallbacks:** Every new surface honors `accessibilityReduceMotion` (no blur animations, instant lyric swap, animated canvas paused), `accessibilityReduceTransparency` (opaque material fallback), and `colorSchemeContrast == .increased`.

### Exact Placement of Phase 1 Features

| Feature | macOS HIG Component & Location | Liquid Glass & Accessibility Spec |
| --- | --- | --- |
| **Sleep Timer & Skip Silence** | Inside existing `AudioLabsSheet` (popover/sheet from floating player bar) | Regular Liquid Glass container with opaque nested control groups. Sleep Timer uses a segmented/picker preset (`15m`, `30m`, `60m`, `End of Track`) + active countdown pill in the sheet header. No extra clutter added to `FloatingGlassPlayerBar`. |
| **Lyrics Translation** | Single compact capsule button in `WordSyncedLyricsView` header next to provider credit | Neutral glass capsule; tinted only when translated view is active. Under Reduce Motion, swaps text immediately without transition animation. |
| **Stats for Nerds** | Opt-in floating **Popover** triggered by tapping the codec/quality badge in `ImmersiveNowPlayingView` / `TrackInfoSheet` | Regular Liquid Glass popover (`one popover at a time`, never stacked) containing opaque grouped key-value rows (`monospacedDigit()` for sample rate, bitrate, LUFS, buffer). |
| **Animated Album Canvas** | Background layer inside `ImmersiveNowPlayingView` (`AVPlayerLayer` looping muted local cached MP4) | Controls floating over video use **Clear Liquid Glass** with a **35% dark dimming scrim** over bright frames so glyphs maintain ≥4.5:1 contrast. Automatically paused and falls back to static artwork/`MeshGradient` when Reduce Motion is enabled. |
| **Downloads, Local Library & Replay** | Top-level items under `Section("Library")` in `RootSplitView` sidebar (keeps sidebar ≤2 levels deep, all items have consistent SF Symbols) | Sidebar extends content background beneath it; detail views use **opaque grouped cards** and inset-grouped lists with `0.5pt` hairlines. Destructive actions (`Remove Download`, `Remove Folder`) use `.destructive` role. |
| **Proxy Settings** | New **Network** tab in `SettingsView` (`Cmd+,`) | Standard macOS Settings form: Protocol picker (`Off`, `HTTP`, `SOCKS5`), host/port fields, password stored in Keychain (never prepopulated in plain text), and a primary **Test Connection** button with inline status feedback (no alert dialogs). |

---

## 8. SwiftPM + UniFFI Build Integration

### Prerequisite (One-Time Local Setup)
Install the Rust toolchain on this Mac:
```bash
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
rustup target add aarch64-apple-darwin
```

### Build Script Flow (`Scripts/build-rust.sh`)
1. `cargo build --release --target aarch64-apple-darwin -p kres-ffi`
2. Generate Swift bindings via `uniffi-bindgen generate --library ... --language swift --out-dir build/uniffi`
3. Package `libkres_ffi.a` + C header + `module.modulemap` into `build/KresCoreFFI.xcframework`
4. Copy generated `KresCoreFFI.swift` into `Sources/KresCoreBindings/`
5. `Package.swift` declares:
   - `.binaryTarget(name: "KresCoreFFI", path: "build/KresCoreFFI.xcframework")`
   - `.target(name: "KresCoreBindings", dependencies: ["KresCoreFFI"])`
   - `Rush` depends on `KresCoreBindings` (and `RushCore` during incremental migration, until `RushCore` is retired)
6. `Scripts/bundle-app.sh` invokes `./Scripts/build-rust.sh` before `swift build -c release --arch arm64`.

---

## 9. Existing File Reuse Map (Don't Build from Scratch)

### A. `/Users/mac/Documents/Projects/rust-glass-0.4.0` (MIT / Apache-2.0 — Direct Reuse Allowed)

> Note: Spring tunings (`animation.rs`, `press.rs`, `thumb.rs`) and material constants (`material.rs`, `gpu/glass.wgsl`) are **already ported** into `Sources/Rush/UI/Theme/RustGlassEngine.swift`. If a pure-Rust cross-platform UI or custom Metal shader pass is added later, reuse these directly:

| File | Reuse Role |
| --- | --- |
| `crates/rust-glass/Cargo.toml` | Pre-tested `wgpu 30` + `winit` + `accesskit` + `cosmic-text` dependency stack (macOS Metal compatible). |
| `crates/rust-glass/src/gpu/{glass,blur,shape,stats}.wgsl` | GPU refraction, chromatic dispersion, half-res mip blur, SDF shape fusion, and luminance sampling shaders. |
| `crates/rust-glass/src/{material,theme,animation}.rs` | Optical presets, glass tint, Reduce Motion/Transparency/Contrast flags, and interruptible springs. |
| `examples/showcase/src/pages/{player,settings,lists,menus}.rs` | Reference screens for Music Player, Settings rows, virtualized/reorderable lists, and glass menus. |
| `crates/rust-glass/src/widgets/{slider,tab_bar,thumb,toast,dialog}.rs` | Droplet lens slider, lifting tab blob, toasts, and modal widgets. |
| `crates/rust-glass/src/accessibility.rs` | Pre-wired `AccessKit` screen-reader tree. |

### B. `/Users/mac/Documents/Projects/ytplayer` (Own MIT Assets — Keep & Wire to Rust)

| File | Reuse Role |
| --- | --- |
| `WebRemote/index.html` | Serve as-is from Rust `axum` (`kres-integrations`) instead of rewriting the Web Remote UI. |
| `Scripts/bundle-app.sh` & `Scripts/build-dmg.sh` | Existing macOS `.app` bundle, `Info.plist`, signing, and DMG scripts — call `build-rust.sh` from `bundle-app.sh`. |
| `Package.swift` | Add `.binaryTarget(name: "KresCoreFFI", ...)` alongside existing targets during incremental migration. |
| `Tests/RushTests/RushCoreTests.swift` | Reuse test cases as parity checks when porting `RushCore` → Rust. |
| `Sources/Rush/UI/Components/AirPlayRoutePickerView.swift`, `ArtworkMeshBackdrop.swift`, `RustGlassEngine.swift` | Keep native AirPlay 2 picker, `MeshGradient` backdrop, and tuned Liquid Glass physics. |
| `Sources/RushCore/Models/Models.swift` | Mirror domain schema 1:1 into `kres-domain`. |
| `Sources/RushCore/{InnerTube,Lyrics,Playback,Integrations}/*.swift` | Port logic 1:1 into the corresponding `kres-*` crates. |

### C. `BitChord-1.11` Inside `ytplayer/` (GPLv3 — Clean-Room Spec Only)

| Directory / Files | Specification For |
| --- | --- |
| `data/canvas/{AppleMusicCanvas,CommunityCanvas,CanvasCache}.kt` | `kres-canvas` endpoint flow & cache policy |
| `data/stats/{ListeningRecorder,ListeningStats,BucketMath}.kt` | `kres-stats` play qualification & Replay bucket math |
| `download/{Downloader,DownloadStore,MediaTagger,LyricsTag}.kt` | `kres-library` download state machine & tag layout (implemented with Rust `lofty`) |
| `data/lyrics/EmbeddedLyrics.kt` | Reading embedded lyrics from local files via `lofty` |
| `docs/{LYRICS_TRANSLATION,PROXY}.md` | Translation batching/timing rules & fail-closed proxy behavior |

*(Skip `BitChord-1.8/` — superseded by `1.11`, and `Cider-main/` — Electron/JS.)*

---

## 10. Incremental Strangler Migration Roadmap

| Milestone | Scope | Verification Gate |
| --- | --- | --- |
| **M0: Rust + UniFFI Foundation** | Create `rust/` workspace, `kres-domain`, `kres-net` (Proxy), `kres-store` (SQLite), `kres-ffi`, `Scripts/build-rust.sh`, and Swift `KeychainSecretStore` bridge. | `cargo test` passes; `KresMusic.app` builds and launches calling a Rust ping + Proxy test from Settings → Network. |
| **M1: Lyrics + Translation + Canvas** | Implement `kres-lyrics` (11+ providers + zero-key translation) and `kres-canvas`. Replace Swift `LyricsRepository`. Add Translation capsule & Canvas backdrop in SwiftUI. | Word-sync TTML, fallback providers, translation toggle, and Reduce Motion canvas fallback verified. |
| **M2: Offline Downloads, Local Library & Replay** | Implement `kres-library` (`lofty` tagging + `notify` watcher) and `kres-stats`. Add Downloads, Local Library, and Replay sidebar views (opaque grouped content layer). | Offline track plays with Wi-Fi off; local FLAC/ALAC files appear live; Replay charts update. |
| **M3: InnerTube & Range Proxy in Rust** | Port `InnerTubeClient`, `InnerTubeParser`, `StreamResolver`, `YouTubeCipherSolver` to `kres-innertube` routed through `kres-net` proxy. Retire Swift InnerTube files. | Search, Home, Explore, Playlists, and stream resolution work identically via Rust. |
| **M4: Pure-Rust Audio & DSP Engine** | Implement `kres-audio` (`symphonia`, 10-band EQ, Vibrant Bass, spatial/IR, `-14 LUFS`, crossfade, **Skip Silence**, **Sleep Timer**, **Stats for Nerds**, `cpal`/CoreAudio + AirPlay 2 device-change handling). Retire `DualDeckAudioEngine` & `AudioDSPProcessor`. | Gapless/crossfade, EQ, Skip Silence, Sleep Timer fade-out, Stats for Nerds popover, and AirPlay switching verified. |
| **M5: Integrations & Swift `RushCore` Retirement** | Port Discord IPC, Last.fm/ListenBrainz scrobbling, and Web Remote (`:26369`) to `kres-integrations`. Delete `Sources/RushCore`. | Full end-to-end app test with zero Swift business logic remaining. |
