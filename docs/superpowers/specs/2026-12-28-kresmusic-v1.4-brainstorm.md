# KresMusic v1.3.3 Release Prep & v1.4 Feature Brainstorm

**Date:** 2026-12-28
**Status:** Design / Brainstorm Gate (NO product code modified)
**Baseline:** `0d60a7d` (`v1.3.2`), MIT License, macOS 26+ Apple Silicon (`aarch64-apple-darwin`), Swift 6.2 + Rust edition 2024
**Inputs synthesized:**
- `#26` — Codebase audit & `sleepytoken` roadmap ([2026-12-28-sleepytoken-roadmap.md](../../research/2026-12-28-sleepytoken-roadmap.md))
- `#27` — `@qa-verifier` live test, Rust, hygiene, bundle size & Recognize proxy health check
- `#28` — `@security-perf` ranked P0–P3 security & performance audit
- `#29` — Live GitHub repo, Pages landing page & clean-room peer recon (`pear-desktop` [MIT]; no AGPL/GPL reuse)
- `#30` — `@researcher` primary-source license & API research ([2026-12-28-kresmusic-next-features.md](../../research/2026-12-28-kresmusic-next-features.md))

---

## 1. Immediate v1.3.3 Release Readiness

> **Release Verdict: HOLD — DO NOT TAG `v1.3.3` YET.**
> Local tests pass cleanly, but **2 P0 blockers** (1 LAN security leak, 1 broken Notch hit-test) plus a **live Cloudflare Worker config failure (`tokenValidFormat: false`)** affect the core experience right now.

### 1.1 Verification Baseline (`#27`)

| Check | Result | Notes |
| --- | --- | --- |
| `swift test --disable-sandbox` | **PASS** (0 warnings) | `RushTests`: **340 / 48 suites** · `KresUITests`: **85 / 17 suites** · Total **425 / 65 suites** |
| `cargo clippy --all-targets` | **PASS** (0 warnings) | 11 Rust crates |
| `cargo test` | **PASS** | **35 passed**, 0 failed (`kres-integrations` has **0 tests** — `#26`, `#27`) |
| `cargo deny check licenses` | **PASS** | Strict permissive allowlist (`rust/deny.toml:5-19`) |
| `cargo audit` | **PASS** (1 allowed warning) | `RUSTSEC-2026-0374` (`basic-toml 0.1.10`, unmaintained, no patched upgrade) |
| Live Recognize Proxy `/health` | **FAIL (config)** | HTTP 200: `{"ok":true,"service":"kresmusic-recognize-proxy","configured":true,"tokenValidFormat":false,"rateLimit":"8/60s"}` — `POST /recognize` returns HTTP 503 (`error_code: 900`) |
| Current bundle sizes | `38 MB` `.app` / `13 MB` `.dmg` / `51 MB` xcframework | `build/KresMusic.app/Contents/MacOS/Rush`: `34 MB`; `libkres_ffi.a`: `53,497,328 bytes` (`#27`) |

### 1.2 Uncommitted Working Tree Status (`#27`)

- **13 modified files** (`+1,233 / -582` lines): `NotchPlayerWindow.swift` (925), `QuickSearchOverlay.swift` (298), `SettingsPages.swift` (270), `SettingsView.swift` (23), `FeatureCustomizationStore.swift` (88), `SongRecognizer.swift` (54), `AppFeatureTests.swift` (4), `FeatureCustomizationTests.swift` (21), `SettingsLayoutTests.swift` (4), `WebRemote/index.html` (10), `WebRemote/tv.html` (14), `docs/index.html` (2), `workers/recognize-proxy/src/index.js` (102).
- **Untracked to commit:** `Tests/RushTests/SongRecognizerErrorTests.swift` (commit alongside `SongRecognizer.swift`).
- **Untracked to `.gitignore`:** `.github/agents/` (48 KB) and `.github/skills/` (2.2 MB, from `npx impeccable install`) — matches existing `.agents/`, `/agent/`, `.claude/` ignore rules (`#27`).

### 1.3 Must-Fix Before Shipping `v1.3.3` (P0 & P1)

| Priority | Issue | Location | Fix | Source |
| --- | --- | --- | --- | --- |
| **P0** | **Live Recognize Proxy broken (`tokenValidFormat: false`)** — `AUDD_API_TOKEN` fails `VALID_TOKEN_PATTERN = /^[\x21-\x7E]+$/;` | `workers/recognize-proxy/src/index.js:15,22-24` | Re-set clean secret via `wrangler secret put AUDD_API_TOKEN`, deploy updated Worker, verify `/health` returns `tokenValidFormat: true` (then hide `tokenValidFormat` from public `/health` per `#28` #6). | `#27`, `#28` |
| **P0** | **Unauthenticated `/ws/tv` & `/api/party/qr.png` leak secret Party join code** — any LAN host gets `#party=<partyCode>`, defeating `removeGuest()` & `rotatePartyCode()` | `Sources/RushCore/Integrations/RemoteControlServer.swift:517-524, 542-548`; `Sources/KresUI/State/AppState+Party.swift:13-29` | Gate `/ws/tv` & `/api/party/qr.png` behind a rotatable `tvToken` (or loopback-only until paired via TV code on Mac Party window); omit `partyCode` from unauthenticated payloads. | `#28` #1 |
| **P0** | **Inverted `activeHitRect` Y-coordinate breaks Notch click/hover passthrough** — `NSHostingView.isFlipped == true`, so `y: envelope.size.height - h` places hit-test box at the *bottom* of the transparent envelope | `Sources/KresUI/Mac/NotchPlayerWindow.swift:10-16, 565` | Set `y: 0` when `isFlipped` (or compute `isFlipped ? 0 : bounds.height - h` inside `NotchPassthroughHostingView.hitTest`). | `#28` #2 |
| **P1** | **Rust core startup proxy is fail-open** — silently falls back to `ProxyConfig::disabled()` on corrupt/invalid config | `rust/crates/kres-ffi/src/lib.rs:288-293` | Propagate error or fail closed with a dead-loopback client instead of direct egress. | `#26`, `#28` #3 |
| **P1** | **`SongRecognizer` bypasses `AppNetwork` proxy & skips HTTPS check** — uses `URLSession.shared` directly (only call site in `Sources/`) | `Sources/RushCore/Sound/SongRecognizer.swift:78-80, 351` | Route uploads through `AppNetwork.shared` / `ProxiedSession.shared`; require `scheme == "https"` (allow `http` only for loopback dev). | `#26`, `#28` #4 |
| **P1** | **Standby prefetch overwrites active track's codec/Atmos badge & sample rate** | `Sources/RushCore/Playback/DualDeckAudioEngine.swift:318-323, 1180` | Return `(item, format)` from `makePlayerItem()` and commit `liveAudioFormat` / `liveSampleRateHz` only when promoted/active + add regression test. | `#26` |
| **P1** | **Stuck Recognition result/error card** — `onClearRecognition` calls `stopListening()`, which only clears `.listening` (leaves `.matched`, `.noMatch`, `.failed` stuck) | `Sources/RushCore/Sound/SongRecognizer.swift:127-129`; `Sources/KresUI/Mac/QuickSearchOverlay.swift:141, 585, 953` | Call `recognizer.reset()` when dismissing/clearing or add `stopListening(resetStatus: Bool = true)`. | `#28` #5 |
| **P1** | **Public Recognize Worker lacks edge/timeout/size guards** — isolate-local `ipHits`, no `AbortSignal.timeout`, chunked upload bypasses `Content-Length` check | `workers/recognize-proxy/src/index.js:27-51, 77, 112-125, 159` | Add `AbortSignal.timeout(15000)`, stream-cap bytes before `formData()`, hardcode filename `"sample.m4a"`, enable Cloudflare edge Rate Limiting Rule, omit `tokenValidFormat` on public `/health`. | `#28` #6 |
| **P1** | **LAN server lacks connection cap, read deadline, WS rate limit & CSP** | `Sources/RushCore/Integrations/RemoteControlServer.swift:481-500, 668-675, 736-820` | Cap concurrent connections (e.g., 64), 5s HTTP header read timeout, per-connection WS frame rate limit, strict `Content-Security-Policy` header. | `#28` #7 |

### 1.4 Quick Release-Hygiene Checklist for `v1.3.3`

- [ ] Fix P0/P1 items above and re-run `swift test --disable-sandbox` + `cargo test` + `cargo clippy --all-targets`.
- [ ] Add `.github/agents/` and `.github/skills/` to `.gitignore`; commit `Tests/RushTests/SongRecognizerErrorTests.swift` (`#27`).
- [ ] Fix `THIRD_PARTY_NOTICES.md:3` ("proprietary software" → MIT open source) (`#30`).
- [ ] Fix `README.md:106` live rendered missing repo link/label under *"Why does macOS show a warning?"*, sync sizes (`13 MB DMG · 38 MB Native App`, `README.md:21`), and add `brew install --cask` / `xattr -cr /Applications/KresMusic.app` tip (`#26`, `#29`).
- [ ] Clean `docs/index.html`: remove empty `0×0` `<img src="">`, update size stats, link `docs/GUIDE.md` in footer; close/update stale GitHub Issue `#3 Known problems & FAQ (v1.0.3 beta)` (`#29`).
- [ ] Bump `Scripts/assemble-app.sh:12-13` (`VERSION="1.3.3"`, `BUILD="15"`), rebuild `.app`/`.dmg`, update `Casks/kresmusic.rb:2-3` version & `sha256` (`#27`).

*(Deferred P2/P3 backlog from `#28` — `QuickSearchOverlay.swift:431-455` morph race, duplicate Notch hover timers, `Task { @MainActor }` mouse/audio tap throttling, `WebRemote` `safeArtURL()` consistency, `remotePairingToken` → `KeychainStore`, cold-start Keychain read off MainActor, Notch `.blur(radius: 40)` GPU cost, `NotchPlayerWindow.swift:1074` overload rename — rolls cleanly into v1.4 Approach A or fast-follow patch.)*

---

## 2. Three Concrete Approaches for v1.4

### License Guardrail (`rust/deny.toml:5-19` & `#30`)
Strictly permissive (**MIT / Apache-2.0 / BSD / ISC / Unlicense / Zlib**).
- **Explicitly excluded:** `SongRec` (**GPL-3.0**), `spotube` (**AGPL-3.0**), `feishin` (**GPL-3.0**), `chromaprint-next` (**MIT AND LGPL-2.1-or-later**), `acoustid/chromaprint` C builds (**LGPL-2.1 / GPL FFTW**), **`symphonia` (MPL-2.0)** unless policy is explicitly relaxed, and **`shazamio-core`** (reverse-engineered Shazam ToS risk; v≤2.0.0 contained GPL-3.0 code).

### Approach Comparison Matrix

| Dimension | **Approach A: Polish, Security & Speed** | **Approach B: Best-in-Class Import, Lyrics & Recognition** | **Approach C: Flagship Native macOS Ecosystem** |
| --- | --- | --- | --- |
| **Core Thesis** | Zero new risk; harden internals, shrink binary, eliminate races & debt, lock down CI. | Solve the #1 user pain points (private playlists, lyrics accuracy, song recognition) with zero backend. | Turn KresMusic into a notarized, auto-updating, audiophile macOS 26 flagship. |
| **Estimated Effort** | **~1.5–2 weeks** | **~2–3 weeks** | **~3–5 weeks** (+ Apple Dev enrollment) |
| **External Cost** | **$0** | **$0** (BYO keys; **$99/yr** optional for ShazamKit) | **$99/yr** Apple Developer Program (strongly recommended) |
| **License Safety** | 100% own MIT code | **MIT / Unlicense** (`csv`, `rusty-chromaprint` optional); open standards (`M3U8`/`XSPF`) | **MIT / Apache-2.0** (`Sparkle`, `lofty`, `claxon`) + Apple SDKs |
| **Main User Impact** | Rock-solid reliability, smaller app, snappier Notch/Quick Search, safer LAN/proxy | Private Spotify 10k-track import, M3U/XSPF, faster ISRC matching, richer synced lyrics | Zero Gatekeeper warnings, 1-click updates, native ShazamKit ($0/req), Control Center, DAC Hog Mode |
| **Key Trade-off** | Fewer headline features for changelog/growth | Doesn't fix Gatekeeper warnings, Sparkle auto-update, or AudD quota without Dev ID | Requires maintainer $99/yr enrollment + provisioning/notarization CI setup |

---

### Approach A — Polish, Security & Speed Focus
**Scope:**
1. **CI & Security Hardening (`#26`, `#27`, `#28`):** Add `cargo test`, `cargo clippy -- -D warnings`, `cargo deny check licenses`, `cargo audit`, and optional `swiftlint` to `.github/workflows/ci.yml:1-38`. Add unit tests for `kres-integrations` (0 tests today) and untested `RushCore` types (`HeadphoneCorrection`, `PlaybackNotificationService`, `YouTubeProtocol`, `PitchShifter`).
2. **P2/P3 Performance & Concurrency Fixes (`#26`, `#28`):** Cancel morph race in `QuickSearchOverlay.swift:431-455` + replace 6 `DispatchQueue.main.async*` sites with `Task { @MainActor in }`; unify Notch hover timer + zero `activeHitRect` when collapsed on non-notch displays; replace `.blur(radius: 40)` GPU cost; throttle `NotchPlayerWindow.swift:352` `.mouseMoved` and `SongRecognizer.swift:153-163` audio tap; move `RustCoreBridge.swift:54-62` Keychain read off MainActor; replace `SilenceSkipper.swift:34` scalar loop with Accelerate `vDSP_svesq`.
3. **Hardening & Hygiene (`#26`, `#28`):** Sanitize every `img.src` in `WebRemote/index.html:516,830` & `WebRemote/tv.html:1055,1066,1070,1180` via `safeArtURL()`; move `remotePairingToken` (`AppState.swift:387-390`) to `KeychainStore`; reject missing `Host` header (`RemoteControlServer.swift:591-612`); update stale client strings (`Rush/1.0`, `KresMusic/1.2`, `1.20250101.01.00`) and force-unwraps (`SpotifyCatalog.swift:93`, `AppleMusicCatalog.swift:105,115`).
4. **Rust Size & Dead Code (`#26`, `#28`):** Benchmark `lto = "fat"` + `strip = "symbols"` in `rust/Cargo.toml:32-36` (keeping `panic = "unwind"` for UniFFI) to shrink `libkres_ffi.a` (`51 MB`) and `Rush` (`34 MB`). Wire or remove dead `kres-net::source_overrides`, `kres-innertube::extract_tracks_from_search`, and `kres-store` `lyrics_cache` (`lib.rs:193-216`). Sync `docs/ARCHITECTURE.md:40`.

**Best for:** Stability-first release if you want every existing feature bulletproof before expanding scope.

---

### Approach B — Best-in-Class Music Import, Lyrics & Recognition
**Scope:**
1. **Exportify CSV Import (`#30`):** Parse private/Liked/10,000+ track Spotify playlists locally using Rust `BurntSushi/csv` (**MIT OR Unlicense**), preserving **ISRC**, album, duration, explicit flag. Replaces reliance on Spotify's Feb 2026 Development Mode API (capped at 5 Premium users; shared PKCE Client ID is **not viable**).
2. **M3U / M3U8 / PLS / XSPF Import & Export (`#30`):** Open-spec parsers (zero deps) migrating from Apple Music, VLC, foobar2000, Swinsian, and Navidrome/Subsonic. Optional **BYO Client ID** Spotify PKCE loopback mode for power users.
3. **ISRC-First Concurrent `TrackMatcher` (`#26`, `#30`):** Upgrade `Sources/RushCore/Import/TrackMatcher.swift` with `isrc`, `releaseYear`, album match, and bounded `TaskGroup` (3–4x parallel + jittered retry). *(Note: MusicBrainz API is free non-commercial at 1 req/s.)*
4. **Lyrics & Scrobbling Parity (`#26`, `#30`):** Fix Rust↔Swift `lrc.red` contract mismatch (`rust/crates/kres-lyrics/src/lib.rs:410` `/api/lyrics` vs Swift `/search.json` → `/s/{ISRC}.ttml`) and `x-bg`/`x-translation`/`x-roman`/duet spans (`:475`); wire SQLite `lyrics_cache` CRUD (`kres-store/src/lib.rs:193-216`); add LRCLIB `/api/search` + SimpMusic to Swift `LyricsRepository.swift`. Add **Last.fm/ListenBrainz Phase 2**: SQLite offline retry queue, browser OAuth (`auth.getToken`), `track.love`, `recording_mbid` (note Last.fm non-commercial ToS).
5. **Recognition Hardening & Optional Local Fingerprinting (`#30`):** Keep AudD strictly BYO-token for unsigned builds; optionally add **`rusty-chromaprint` (MIT)** for *untagged local audio files* paired with a user-supplied AcoustID key (flagging AcoustID commercial/CC BY-SA terms). *(Avoids noisy-mic failure and avoids GPL `SongRec` / LGPL `chromaprint-next`.)*
6. **Subsonic/Navidrome Phase 2 & Clean-Room Polish (`#26`, `#29`):** `star`/`unstar`, `scrobble`, `getLyricsBySongId`, `maxBitRate`, pagination/sort, plus clean-room **shareable JSON theme presets** (inspired by `pear-desktop` [MIT]).

**Best for:** Maximum user-facing feature growth at **$0** cost without waiting for Apple Developer enrollment.

---

### Approach C — Flagship Native macOS 26 Ecosystem
**Scope:** *(Best executed with Apple Developer Program — **$99/yr** — which unlocks 4 blockers in one stroke: Gatekeeper Notarization, native ShazamKit Error 202 fix at `$0/req`, Hardened Runtime for Sparkle 2, App Groups, and native MusicKit!)*
1. **Apple Developer Signing + Notarization + Native ShazamKit (`#30`):** Eliminate macOS "Open Anyway" warning and eliminate shared AudD Worker costs permanently (`SHSession` code already exists in `SongRecognizer.swift`).
2. **Sparkle 2 In-App Auto-Updater (`sparkle-project/Sparkle`, MIT) (`#30`):** Replace browser-link `UpdateChecker.swift` with signed EdDSA `appcast.xml` one-click delta updates from GitHub Releases.
3. **macOS 26 `ControlWidget` + `systemLarge` Widget + App Group (`#30`):** Control Center toggles (Play/Pause, Skip, Quick Search, Recognize, Karaoke) + `systemLarge` Queue/Lyrics snapshot; migrate `KresWidgetLink.folder` (`Sources/KresShared/NowPlayingSnapshot.swift:45-53`) to an App Group container.
4. **App Intents Phase 2 + Expanded MediaRemote (`#26`, `#30`):** `SetFocusFilterIntent` (e.g., *Work* Focus → Private Session / hide Pet), `PlaylistEntity`/`TrackEntity` queries, Spotlight `IndexedEntity`, plus `NowPlayingBridge.swift` remote commands (`likeCommand`, ±15s skip, repeat/shuffle/rate).
5. **CoreAudio Exclusive Hog Mode & Auto Sample-Rate Switching (`#30`):** Bit-perfect USB DAC output (`kAudioDevicePropertyHogMode`, `NominalSampleRate`, automatic 44.1–192 kHz switching with graceful release).
6. **Lossless Local Audio Phase 2 (`#26`, `#30`):** Tag/artwork/ReplayGain reader using **`lofty` (MIT OR Apache-2.0)** + **`claxon` (Apache-2.0)** + native `ExtAudioFile` / `AVAudioPlayerNode` sample-accurate gapless playback & `.cue` sheets. *(Strictly skips MPL-2.0 `symphonia` unless license policy changes.)* Also consider Apple **MusicKit** native import to retire fragile `serialized-server-data` scraping.
7. **Stretch (v1.5):** `AUAudioUnit` (AUv3/AUv2) plugin hosting in `AudioDSPProcessor` (L, 5–7 days).

**Best for:** Turning KresMusic into the undisputed native macOS audiophile YouTube Music player.

---

### Recommended Pick

**Recommended: Staged Approach B → C (with Approach A's CI/P2 hygiene interleaved).**
Specifically, if **$99/yr Apple Developer Program** enrollment is approved now, jump straight to **Approach C Milestone 1** (Notarization + ShazamKit + Sparkle 2) alongside **Approach A's CI gates** and **Exportify CSV + M3U8** from **Approach B** — that removes the three biggest real-world friction points (Gatekeeper warning, broken/quota-limited Song Recognition, and 100-track/private Spotify import) in one crisp `v1.4.0` release.
If staying at **$0** for now, ship **Approach B (minus MusicKit)** + **Approach A CI/P2/binary-size fixes** as `v1.4.0`, and defer Sparkle 2 / App Group / ShazamKit until signing is funded.

---

## 3. Goals, Non-Goals & Anti-Goals

### Goals
- Ship a secure, un-broken **`v1.3.3`** patch first (fixing both P0s, live Recognize proxy config, and fail-open proxy/standby badge P1s).
- Keep KresMusic **100% free, open source (MIT), local-first, and zero-telemetry**.
- Strictly honor `rust/deny.toml:5-19` permissive licensing (**MIT / Apache-2.0 / BSD / ISC / Unlicense / Zlib**).
- Close the CI blind spot so every future PR runs Rust lint/tests/license/audit gates automatically.
- Reduce reliance on fragile web scrapers (`serialized-server-data`, 100-track Spotify embed) and paid/shared third-party API quotas.

### Non-Goals
- **No iOS/iPadOS revival** (`archive/ios` stays archived; macOS 26+ Apple Silicon only).
- **No backend server / user accounts / cloud sync service** hosted by KresMusic (keep Cloudflare Worker minimal or retire it once ShazamKit signing lands).
- **No Chromecast / Google Cast** in v1.4 (AirPlay via `AVRoutePickerView` suffices for now).
- **No full Swift→Rust rewrite** of playback/UI/InnerTube in v1.4; wire existing high-value Rust crates incrementally.
- **No `AUAudioUnit` plugin hosting** in v1.4.0 (belongs in v1.5+ after Exclusive Hog Mode & gapless stabilize).

### Anti-Goals (Explicitly Forbidden)
- **NO GPL/AGPL code reuse** (`SongRec`, `spotube`, `feishin`, GPL FFTW builds) or unapproved copyleft deps (`chromaprint-next` LGPL-2.1+, `symphonia` MPL-2.0 unless explicitly exempted).
- **NO reverse-engineered Shazam endpoints** (`shazamio-core`) in shipping builds.
- **NO shared embedded Spotify OAuth Client ID** (broken by Feb 2026 5-user Development Mode limits).
- **NO ad-hoc Sparkle 2 updates** shipped without Hardened Runtime/EdDSA validation strategy.
- **NO hardcoded commercial-violating API keys** for AcoustID / Last.fm / MusicBrainz.
- **NO fail-open proxy fallbacks** anywhere in Swift or Rust.

---

## 4. Design Questions for the User (Decision Gate Before Coding)

Please confirm these 5 choices before implementation begins:

1. **v1.3.3 Scope Cut:** Should we land *only* the P0/P1 fixes + live Recognize proxy token reset + `.gitignore`/doc fixes in `v1.3.3`, or also include the quick P2 fixes (Quick Search morph race, `WebRemote` `safeArtURL`, `remotePairingToken` → Keychain)?
2. **Apple Developer Program ($99/yr):** Are you enrolling before v1.4 (unlocking **Notarization + native ShazamKit `$0/req` + Sparkle 2 + App Group + MusicKit**), or should v1.4 stay **$0 / ad-hoc signed**?
3. **v1.4 Direction:** Pick **Approach A**, **Approach B**, **Approach C**, or the **Recommended Staged Combo** (CI + Exportify CSV/M3U8 + Lyrics/Scrobble Phase 2 + whichever C items match Q2)?
4. **Rust Audio Policy (`symphonia` vs `claxon`+`ExtAudioFile`):** Confirm we keep the **strict MIT/Apache-2.0 rule** (using `lofty` + `claxon` + native `ExtAudioFile` for lossless FLAC/ALAC gapless), or are you willing to explicitly allow `MPL-2.0` (`symphonia`, already listed in `rust/deny.toml`) unmodified?
5. **Public Recognize Proxy Strategy:** Once `AUDD_API_TOKEN` is re-set cleanly, do you want to (a) harden the public Cloudflare Worker with Cloudflare Rate Limiting + Turnstile/signed client header until Dev ID ShazamKit ships, or (b) switch KresMusic to **BYO AudD token** for unsigned source builds to stop exposing your personal quota?
