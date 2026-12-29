# KresMusic Prioritized Roadmap (Post-v1.5.0)

This roadmap synthesizes findings from the Pass 1 and Pass 2 autonomous audits of `Sources/`, `WebRemote/`, `rust/crates/`, `docs/`, `swiftlint`, and `cargo audit`. It avoids duplicating existing features (Dual-Deck gapless/crossfade, Smart Mix, SponsorBlock, Skip Silence, Night Mode DRC, Signalsmith Stretch key shift, 29 AutoEq profiles, Per-Device Audio Profiles, Lyric-Anchored A–B Practice Loop, Notch Player, Quick Search, ShazamKit, Karaoke, Party Mode, TV Stage, Spotify Connect, Subsonic/Navidrome, Local Library, Replay, Discord/Last.fm/ListenBrainz, HTTP/SOCKS5 proxy).

---

## 1. Architecture Evolution

### A. Decide Single Source of Truth for Networking & Lyrics (Rust vs. Swift)
- **Current state:** `docs/ARCHITECTURE.md` notes duplicate stacks: `rust/crates/` contains `kres-innertube`, `kres-lyrics`, `kres-canvas`, and `kres-integrations`, while `Sources/RushCore/` still runs Swift equivalents (`InnerTubeClient`, `LyricsRepository`, `ScrobbleService`). Only `RustCoreBridge.swift` calls Rust (`proxy`, `downloads`, `local folders`, `Replay`, `sleep timer`, `translation`, `canvas`).
- **Decision point:**
  - **Option A (macOS-first lean):** Retire unused Rust `kres-innertube`/`kres-lyrics` parity code if macOS remains the sole active platform, cutting build complexity and keeping `KresCoreFFI` focused on SQLite/local tags (`lofty`)/Replay/proxy.
  - **Option B (Cross-platform core — aligns with `windows_compatibility_audit`):** Finish migrating InnerTube + lyrics + scrobbling into Rust behind `KresCoreFFI`, exposing async streams rather than blocking `self.rt.block_on(...)` on FFI threads.
- **Technical risk:** `KresCoreHandle` currently uses `self.rt.block_on(...)` for `test_proxy_connection` and `fetch_lyrics`, which can stall caller threads if misused from main/UI actors. Any expanded FFI surface must use async UniFFI methods or explicit Swift background executors.

### B. File-Size & Complexity Refactoring (Existing SwiftLint Errors)
Targeted splits only (no behavior changes):
1. `Sources/RushCore/Integrations/RemoteControlServer.swift` (1,164 lines) → split HTTP routing, WebSocket frame codec, and TV/QR auth helpers.
2. `Sources/RushCore/Playback/RangeProxyServer.swift` (809 lines) → split LRU chunk cache (`ChunkLRUCache`) and HTTP range parser.
3. `Sources/RushCore/Import/PlaylistFileImport.swift` (671 lines) → split Apple Music XML + XSPF parsers into `PlaylistXMLImport.swift`.
4. `Sources/RushCore/Playback/DualDeckAudioEngine.swift` (655 lines) → extract observer & periodic-tick wiring into `DualDeckAudioEngine+Observers.swift`.

### C. Rust Dependency Hygiene (`cargo audit`)
- `cargo audit` currently reports 2 unmaintained transitive crates (0 known vulnerabilities):
  - `basic-toml 0.1.10` (`RUSTSEC-2026-0374`)
  - `paste 1.0.15` (`RUSTSEC-2024-0436`)
- Action: Re-check upstream upgrades during `Cargo.lock` refresh cycles (e.g., `uniffi`, `lofty`, `rusqlite`).

---

## 2. Standout Future Features (With Prior-Art Notes)

### 1. Importable Custom AutoEq / Parametric EQ Profiles (`.txt` / `.json`)
- **Prior art:** *AutoEq* (`autoeq.app`), *SoundSource*, *eqMac*.
- **Pitfall:** Built-in lists (currently 29 headphones) never cover every IEM, studio monitor, or custom tip setup.
- **Design:** Parse standard AutoEq GraphicEQ / ParametricEQ `.txt` files (filter type, freq, gain, Q, preamp) with strict size/line/numeric validation, attach them to Per-Device Audio Profiles (`AudioDeviceProfileManager`), and auto-compute `headroomAttenuationDb`.

### 2. Procedural Ambient Soundscape Layer Mixer + Focus Timer
- **Prior art:** *Noisli*, *Endel*, *Noise Player* (separate background apps).
- **Pitfall:** Bundling looped MP3/WAV ambience bloats the DMG and creates audible loop seams; separate apps decouple playback from KresMusic's Sleep Timer and Media Keys.
- **Design:** Zero-asset, real-time procedural DSP generators (brown/pink noise, filtered rain texture, subtle vinyl warmth) inside `AudioDSPProcessor` (RT-safe, zero allocations), mixed underneath YouTube Music with a single Focus/Pomodoro session timer that gently ducks music during breaks.

### 3. Per-Device Safe Volume Ceiling & Preamp Trim
- **Prior art:** *SoundSource*, *macOS Headphone Safety*.
- **Pitfall:** Switching from low-sensitivity planar headphones to high-sensitivity IEMs or desktop monitors can cause sudden loudness spikes.
- **Design:** Store an optional `maxVolume` cap and preamp offset per `AudioOutputDevice` ID inside `SavedAudioDeviceProfile` (never mutating macOS system volume keys, only KresMusic's own `AVPlayer` gain).

### 4. Multi-Line Lyric Range Selection & Keyboard Practice Shortcuts
- **Prior art:** *Anytune*, *Amazing Slow Downer*.
- **Pitfall:** Context-menu actions work well for single lines and incremental A/B setting, but musicians and language learners benefit from `Shift`-clicking two lyric lines to loop the whole chorus, plus single-key shortcuts (`[` set A, `]` set B, `\` toggle/clear loop) inside Now Playing & Karaoke.

### 5. Paired-Owner Web Remote A–B Loop & Device Profile Controls
- **Prior art:** *Cider Remote*.
- **Pitfall:** Exposing DSP/loop controls to Party guests violates least privilege.
- **Design:** Keep Party guests and TV Stage read-only for DSP/loop state; allow paired owners (`.phone` / `.pin` / `.thisMac`) to toggle/clear an active A–B loop and view the active output device badge.

### 6. Local Spectral Energy Arc Queue Reshaper (Offline / On-Device)
- **Prior art:** *Spotify Smart Shuffle / AutoMix*, *Mixxx*.
- **Pitfall:** Cloud AI APIs leak listening history and add latency/API-key friction.
- **Design:** Compute lightweight local RMS energy + spectral centroid summaries for cached/local/Subsonic tracks and offer one-click `"Warm-up → Peak → Cool-down"` queue sorting entirely on-device.

---

## 3. Milestones

| Milestone | Scope | Exit Criteria |
| --- | --- | --- |
| **M1 — Hardening & Hygiene** | Split the 4 oversized Swift files flagged by `swiftlint`; replace `basic-toml`/`paste` once upstream releases land; add `RangeProxyServer` integration test exercising `Origin`, `Host`, `405`, and 5s timeout. | `swiftlint` errors = 0 across touched files; all Swift/Rust tests green. |
| **M2 — Audio Profiles v2** | AutoEq `.txt` parser + per-device preamp trim & optional safe `maxVolume` cap + unit tests. | Arbitrary community IEM/headphone EQ imported cleanly and isolated per device UID. |
| **M3 — Practice Studio Polish** | `Shift`-click multi-line lyric loop selection, `[`/`]`/`\` shortcuts, optional per-loop acoustic metronome tick or count-in. | Full hands-free lyric-anchored practice workflow in Now Playing and Karaoke. |
| **M4 — Ambient Focus Layer** | RT-safe procedural rain/brown-noise/vinyl generator + Focus/Pomodoro timer integrated with `AudioLabsSheet` and Sleep Timer. | Zero allocations on RT audio thread; zero bundled audio assets; CPU overhead < 1% on Apple Silicon. |

---

## 4. Quick Wins (< 1 hour each)

1. Add a unit test verifying `ScrobbleService.saveQueue()` creates `pending-scrobbles.json` with `0600` permissions and `isExcludedFromBackup = true`.
2. Add a UI indicator on `AudioDeviceProfileManager` when `resetActiveDeviceProfile` clears a saved EQ, offering a brief Undo action notice (`ActionNotice`).
3. Add explicit `Host`/`Origin` loopback integration tests using ephemeral `NWConnection` against `RangeProxyServer` and `RemoteControlServer` (including malformed non-`/` HTTP paths).
4. Add a `swift-format` or `swiftlint` CI job scoped to changed files (`--diff`) so new PRs stay warning-free.
5. Check `KresWidget` & `NowPlayingSnapshot` for whether displaying an active A–B loop badge improves at-a-glance status during practice.
