# KresMusic Autonomous Research Report & Actionable Plan

**Generated:** 2026-12-30  
**Repository:** `/Users/mac/Documents/Projects/ytplayer` (`v1.5.1` pre-release, `fd77fd2`)  
**Scope:** Automated repository scan, technical bottleneck identification, prior-art/best-practice synthesis, and prioritized implementation plan.

> [!NOTE]
> **Skill Status:** The `@orchestra-research/ai-research-skills` package (`autoresearch`) was **not installed** in `.agents/skills/` or global agent directories (the interactive TUI installer was canceled earlier before selecting skills). This research pass adapts the `autoresearch` loop (scan → hypothesize → benchmark/verify → plan) using the already-installed performance & engineering skills: `axiom-performance`, `rust-performance`, `swift-performance-optimization-skill`, and `m10-performance`. To install `autoresearch` later, run `npx @orchestra-research/ai-research-skills` in your terminal.

---

## 1. Repository Profile & Inferred Architecture

- **Product:** **KresMusic** — a free, open-source, native **macOS 26+ (Apple Silicon)** YouTube Music player with word-synced lyrics, liquid-glass UI, Dual-Deck audio, AutoEq, Spotify Connect, Apple Music XML import, Subsonic/Navidrome, Local Library, Karaoke, Party Mode, Web Remote, Widgets, and Siri/Shortcuts.
- **Scale:**
  - **Swift:** **63,092 LOC** across `Sources/` (`90` test files in `Tests/`), `swift-tools-version: 6.2`, `.macOS(.v26)`.
  - **Rust:** **5,650 LOC** across **11 workspace crates** (`rust/Cargo.toml`, Edition 2024, `resolver = "3"`, `uniffi = 0.29`, `rusqlite = 0.41`, `reqwest = 0.12`, `tokio = 1`, `criterion = 0.8`), `12` crate modules with unit tests.
  - **C/C++ DSP:** `Sources/KresStretch` (Signalsmith Stretch, MIT).
- **Bridge Model:** Single Swift entry point `Sources/KresUI/State/RustCoreBridge.swift` calling `KresCoreFFI.xcframework` (UniFFI). Other Rust crates (`kres-innertube`, `kres-lyrics`, `kres-canvas`, `kres-integrations`) are intentionally retained as the portable logic core for a future Windows app.
- **Release Profile (`rust/Cargo.toml`):** Already optimized (`opt-level = 3`, `lto = "fat"`, `codegen-units = 1`, `panic = "unwind"` for UniFFI safety, `strip = "symbols"`). `KresMusic.app` is **20 MB** and `KresMusic.dmg` is **11 MB**.
- **Security Posture:** `cargo audit -f rust/Cargo.lock` reports **0 known vulnerabilities** and 2 unmaintained transitive crates (`basic-toml 0.1.10` / `RUSTSEC-2026-0374`, `paste 1.0.15` / `RUSTSEC-2024-0436`). `cargo deny --manifest-path rust/Cargo.toml check licenses` passes cleanly.

### Largest Code Hotspots (LOC)
| Layer | File | Lines |
| --- | --- | ---: |
| Swift UI | `Sources/KresUI/Shared/Screens/HomeAndExploreViews.swift` | 1,337 |
| Swift Auth | `Sources/RushCore/Auth/YouTubeAuthManager.swift` | 1,008 |
| Swift UI | `Sources/KresUI/Shared/Player/ImmersiveNowPlayingView.swift` | 981 |
| Swift Motion | `Sources/KresUI/Shared/Theme/RushMotionEngine.swift` | 911 |
| Swift Parsing | `Sources/RushCore/InnerTube/InnerTubeParser.swift` | 880 |
| Rust Lyrics | `rust/crates/kres-lyrics/src/lib.rs` | 1,295 |
| Rust FFI | `rust/crates/kres-ffi/src/lib.rs` | 971 |
| Rust Store | `rust/crates/kres-store/src/lib.rs` | 966 |

---

## 2. Highest-Impact Technical Bottlenecks & Hypotheses

### H1 — Blocking `self.rt.block_on(...)` Across the UniFFI Boundary (**High Impact**)
- **Evidence:** `rust/crates/kres-ffi/src/lib.rs` exposes **7 synchronous network-bound methods** wrapping async Tokio futures in `self.rt.block_on(...)`:
  - `test_proxy_connection` (L415)
  - `fetch_lyrics` (L445)
  - `translate_lyrics` (L466)
  - `resolve_canvas` (L479)
  - `download_track` (L514)
  - `search_songs` (L667)
  - `submit_listen` (L715)
- **Why it matters:** Calling synchronous `block_on` from Swift's cooperative thread pool pins a pool worker thread for the full HTTP round-trip (up to request timeout), risking thread-pool starvation under concurrent fetches (lyrics + canvas + search + download) or accidental stalls if called from `@MainActor`.
- **Literature / Best Practice:** UniFFI 0.29+ natively supports `async fn` exports bridged directly to Swift `async`/`await` via `RustFuture` handles without blocking calling threads (Mozilla UniFFI async docs; avoids re-entrancy deadlocks and Swift cooperative-pool starvation).
- **Hypothesis:** Migrating the 7 network methods to native UniFFI `async fn` (keeping a single `OnceLock<Runtime>` / shared Tokio runtime) eliminates blocked Swift cooperative threads during concurrent network calls and reduces tail latency for simultaneous lyrics + canvas + proxy actions.
- **Experiment / Benchmark:** Measure Swift cooperative-pool concurrency with 10 simultaneous `fetchLyrics` + `resolveCanvas` calls against a local delayed mock server (`500 ms` delay). Target: total wall time `≈ 500 ms` (vs. linear/stalled queueing under saturated threads) and `0` main-thread hangs in Instruments (*Time Profiler / Hangs*).

---

### H2 — Blocking Lock Inside Real-Time Audio Render Callback (**High Impact / Stability**)
- **Evidence:**
  - `Sources/RushCore/Playback/AudioDSPProcessor.swift:351` correctly uses **non-blocking** `mailbox.withLockIfAvailable` on the CoreAudio RT thread.
  - **However**, `Sources/RushCore/Playback/AmbientSoundscape.swift` (L131, L140) uses **blocking** `lock.withLock` inside its audio render block.
- **Why it matters:** CoreAudio render callbacks run at real-time priority (`5–20 ms` deadlines). Any blocking mutex acquisition risks priority inversion when the UI/main thread holds `lock` while updating ambient layer sliders, causing audible clicks/dropouts.
- **Literature / Best Practice:** Apple CoreAudio / `AVAudioSourceNode` / `MTAudioProcessingTap` guidance mandates zero allocation and zero blocking locks on the render thread — use try-lock (`withLockIfAvailable`) or lock-free double-buffered/atomic parameter snapshots.
- **Hypothesis:** Replacing `lock.withLock` in `AmbientSoundscape`'s render path with `withLockIfAvailable` + a local cached parameter struct (matching `AudioDSPProcessor.swift`) eliminates priority-inversion risk with zero added CPU or memory overhead.
- **Experiment / Benchmark:** Stress-test toggling ambient layers / dragging sliders at 60 Hz while rendering 512-frame buffers in a unit test or Instruments *Core Audio / Allocations* template. Target: `0` lock waits and `0` heap allocations inside the render loop.

---

### H3 — GitHub Actions CI Runtime (~17 min) & Missing Swift Build Caching (**Medium-High Developer Velocity Impact**)
- **Evidence:** CI run `52675669166` passed every step cleanly, taking **17m 03s** on `macos-26` arm64 runners.
  - Rust builds are cached via `Swatinem/rust-cache@v2`.
  - **Neither SwiftPM (`.build`) nor `build/KresCoreFFI.xcframework`** is cached between runs.
  - `actions/checkout@v4` triggers a **Node.js 20 deprecation warning** on runners.
- **Why it matters:** Because `ci.yml` compiles Rust *and* Swift tests *and* the full Release app bundle on every push to `main`, every push waits ~17 minutes on scarce macOS arm64 runners.
- **Hypothesis:** Adding `actions/cache@v4` (keyed on `Package.swift` + `Sources/**/*.swift` / `rust/Cargo.lock`) for SwiftPM dependencies & `.build/index-build` (or separating `build-app` from `swift test` with a shared artifact) and bumping `actions/checkout@v5` (when available / Node 24-ready) can cut CI duration by **~35–55%**.
- **Experiment / Benchmark:** Compare wall-clock CI minutes before/after caching on two consecutive pushes to `main` (cold vs. warm cache).

---

### H4 — SwiftUI Body Size & Invalidation Granularity in Top Screens (**Medium UI/Energy Impact**)
- **Evidence:**
  - `HomeAndExploreViews.swift` is **1,337 LOC** and `ImmersiveNowPlayingView.swift` is **981 LOC** (plus `ImmersiveNowPlayingSubviews.swift` at 682 LOC).
  - `RustCoreBridge` and `AppState` drive both playback and browsing; SwiftUI re-evaluates large view bodies whenever any read `@Observable` property changes unless subviews are cleanly isolated.
- **Literature / Best Practice:** Apple SwiftUI Performance guidelines (WWDC *Demystify SwiftUI performance* & `axiom-performance` `swift-performance.md`): narrow `@Observable` read scopes inside leaf subviews, avoid inline heavy formatting/filtering inside `body`, and keep animation phases isolated from static layout trees.
- **Hypothesis:** Splitting `HomeAndExploreViews.swift` by shelf section (Chips, Top Picks, Recents, Mood Grid) and verifying with `Self._printChanges()` / Instruments *SwiftUI* view-body counter that playback-tick updates trigger **0** unnecessary Home/Explore body evaluations will reduce idle playback CPU and energy draw.
- **Experiment / Benchmark:** Measure 60 seconds of active playback (both with Home visible and Now Playing visible) in Instruments (*SwiftUI* + *Energy Log*). Target: `< 1%` unnecessary body evaluations on non-timer shelves.

---

### H5 — Existing Rust Benchmark Coverage & Potential Regressions (**Medium Measurement Gap**)
- **Evidence:** `rust/crates/kres-ffi/benches/perf_bench.rs` already contains **5 Criterion benchmark groups**:
  1. `bench_silence_detector`
  2. `bench_innertube_search`
  3. `bench_ttml_parse`
  4. `bench_stats_aggregate`
  5. `bench_store_and_library`
- **What's already good in `kres-store`:** WAL mode, `synchronous = NORMAL`, dedicated read-only connection, `busy_timeout = 5000`, `temp_store = MEMORY`, `cache_size = -16000`, batched transactions with prepared statements, and composite Replay index `idx_play_events_replay`.
- **Gap:** Criterion benchmarks are not yet tracked as a baseline report or run with `cargo bench` after Rust changes, and `kres-lyrics` (1,295 LOC — largest Rust crate) only benchmarks TTML parsing, not full multi-provider merge/normalization or translation payload diffing.
- **Experiment / Benchmark:** Capture a Criterion baseline on current `main` (`cargo bench --manifest-path rust/Cargo.toml`) and add a micro-benchmark for `LyricsRepository` line/word merging & LRC parsing.

---

### H6 — Credential Storage Trade-Off (`KeychainStore` File-Backed `0600`) (**Security / Architecture Evaluation**)
- **Evidence:** `Sources/RushCore/Auth/KeychainStore.swift` stores credentials in `0700`/`0600` user-only files under `~/Library/Application Support/KresMusic/` (explicitly documented in `docs/ARCHITECTURE.md`).
- **Context:** On macOS, **ad-hoc signed** open-source builds change code signature hash on every update, which causes standard macOS Keychain prompts on every upgrade unless Developer ID notarization is used.
- **Alternative Evaluation:**
  - *Option A (Current):* `0600` files in `0700` dir — zero popups for ad-hoc users, relies on FileVault + POSIX user isolation.
  - *Option B (Data Protection / CryptoKit sealed box):* Keep `0600` files for ad-hoc builds, optionally offer envelope encryption or macOS Keychain opt-in when properly Developer-ID signed.
  - *Option C (Keep documented, add verification tests):* Ensure every secret file (`youtube`, `spotify`, `proxy`, `scrobble`) verifies `0600` + `isExcludedFromBackup = true` and wipes cleanly on logout/reset.
- **Recommendation:** Stay with Option A + C while unnotarized, and revisit macOS Keychain if/when the app gets a Developer ID certificate.

---

## 3. Prioritized Implementation Plan

### Phase 1 — Quick Wins (High Signal, Low Risk, < 1 day)
1. **Fix `AmbientSoundscape.swift` RT-thread lock safety (H2):** Replace blocking `lock.withLock` at L131/L140 inside the render block with `withLockIfAvailable` + local cached struct (mirroring `AudioDSPProcessor.swift`). Add a concurrent slider-stress unit test.
2. **Add SwiftPM caching to `.github/workflows/ci.yml` (H3):** Cache SwiftPM `.build` artifacts keyed by `Package.swift` + Swift sources, cutting CI turnaround from ~17 min toward ~7–10 min.
3. **Record Criterion baseline (H5):** Run `cargo bench --manifest-path rust/Cargo.toml -- --save-baseline v1.5.1` locally and document key numbers in `REPORT.md`.

### Phase 2 — High-Impact Core Upgrades (1–3 days)
4. **Migrate `kres-ffi` network methods from `block_on` to native UniFFI `async fn` (H1):**
   - Start with `fetch_lyrics`, `resolve_canvas`, and `test_proxy_connection` (highest UI concurrency impact).
   - Regenerate `Sources/KresCoreBindings/` via `./Scripts/build-rust.sh` and update `RustCoreBridge.swift`.
   - Verify with concurrent mock-HTTP tests and zero main-thread hangs.
5. **Decompose `HomeAndExploreViews.swift` (1,337 LOC) into shelf components (H4):** Isolate timer/playback state reads from static Home shelves and validate redraw reduction in Instruments (*SwiftUI* template).
6. **Expand `kres-lyrics` Criterion benchmarks (H5):** Add LRC + word-sync normalization benchmarks alongside `bench_ttml_parse`.

### Phase 3 — Medium-Term Hygiene & Portability
7. **Rust dependency hygiene:** Refresh `Cargo.lock` once upstream crates drop `basic-toml` (`RUSTSEC-2026-0374`) and `paste` (`RUSTSEC-2024-0436`).
8. **Cross-platform readiness (Windows core):** Keep `kres-innertube`, `kres-lyrics`, `kres-canvas`, `kres-store`, and `kres-library` async-first behind `kres-ffi` so any future Windows frontend consumes non-blocking APIs from day one.
9. **Credential storage hardening check (H6):** Add automated permission audit test ensuring all credential/cache files enforce `0700`/`0600` + `isExcludedFromBackup = true`.

---

## 4. Verification & Measurement Commands

```bash
# Rust tests, clippy, license & advisory checks
cargo test --manifest-path rust/Cargo.toml
cargo clippy --manifest-path rust/Cargo.toml --all-targets -- -D warnings
cargo deny --manifest-path rust/Cargo.toml check licenses
cargo audit -f rust/Cargo.lock

# Rust Criterion benchmarks (baseline comparison)
cargo bench --manifest-path rust/Cargo.toml

# Swift tests & AppIntents verification
swift test
./Scripts/check-intents.sh build/KresMusic.app
```

---

## 5. Summary Scorecard

| Area | Current State | Priority | Target Outcome |
| --- | --- | --- | --- |
| CoreAudio RT safety | `AudioDSPProcessor` clean; `AmbientSoundscape` uses blocking lock | **P0** | Zero blocking locks in render blocks |
| UniFFI async bridge | 7 methods use `self.rt.block_on(...)` | **P1** | Native UniFFI `async fn` for all network calls |
| CI turnaround | ~17m 03s (all green) | **P1** | ~7–10m via SwiftPM caching |
| SwiftUI granularity | `HomeAndExploreViews` (1,337 LOC) | **P2** | Shelf-level isolation; zero playback-tick redraws on static shelves |
| Rust benchmarks | 5 Criterion groups present | **P2** | Saved baseline + `kres-lyrics` LRC/merge coverage |
| Security / Supply chain | 0 CVEs, 2 unmaintained transitive crates | **P3** | Track upstream replacements; keep `0600` file tests green |
