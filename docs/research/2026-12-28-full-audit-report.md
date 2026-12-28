# KresMusic — Full Multi-Domain Code, Security, Design & Performance Audit

- **Date:** 2026-12-28
- **Repository:** `/Users/mac/Documents/Projects/kres-pro-test` (working tree incl. uncommitted changes post-v1.3.2 fixes)
- **Mode:** Strictly **READ-ONLY** — **zero product files were edited**.
- **Scope:** `Sources/RushCore/`, `Sources/KresUI/`, `rust/crates/` (11 crates), `workers/recognize-proxy/src/index.js`, `WebRemote/` (`index.html`, `tv.html`), `docs/index.html`, `Scripts/assemble-app.sh` & entitlements.
- **Baseline Verification (from `#57`):** Rust `46/46` pass (`clippy -D warnings`, `cargo deny`, `cargo audit` clean), Swift `457/457` pass (`RushTests` 372/372, `KresUITests` 85/85), Release app built & installed at `/Applications/KresMusic.app` (`39 MB`).

---

## 1. Executive Summary & Overall Health Scorecard

KresMusic has strong engineering fundamentals: clean Rust/Swift FFI boundaries, solid remote-control DNS-rebinding/CSRF/rate-limit protections, zero external web font imports (zero font CLS), binary-search lyric sync, bounded `ImageCache` decoding, and standout optical Liquid Glass craft in `RustGlassEngine.swift`.

The remaining gaps cluster around **5 actionable themes**:
1. **Credential/token hygiene** — Subsonic auth params (`u`, `t`, `s`) leak inside `artworkURL` to Party guests, TV browsers, and Discord RPC.
2. **Mac performance hotspots** — `NotchPlayerWindow` unscoped 4 Hz `engine.position` read, `QuickSearchOverlay` always-on 30 Hz `TimelineView` + duplicate `ForEach` mask, `HowToUsePage` live `blur(36)` in a 30 Hz `TimelineView`, and unbounded `integrationsTask` chaining in `AppState`.
3. **Broken navigation & recovery dead-ends** — `SupportPage` routes 5 feature cards to wrong Settings pages; `SongRecognition` failures lack Settings/Privacy CTAs; `SettingsView` hides `isLocked` pages so guests never see `SignInNotice`; expired YouTube cookies lack a re-auth banner.
4. **Cross-surface design & accessibility drift** — 4 different palettes/accents across Mac/WebRemote/TV/Landing; missing `:focus-visible` outlines and `prefers-reduced-motion` on web/TV/docs; TV 10-foot sizing saturates at ≤1080p; `RushButtonStyle` destructive buttons fail WCAG AA (`3.41:1`).
5. **Maintainability & token adoption** — 9 files >1,050 LOC, widespread silent `try?` (58+ across 6 core files), 113 raw `.system(size:)` calls bypassing iOS Dynamic Type, and 54.7% off-4pt-grid spacing literals.

### Overall Health Scorecard (Raw vs. Deduplicated Counts)

| Auditor / Domain | Skills | Critical | High | Medium | Low | Status |
| :--- | :--- | :---: | :---: | :---: | :---: | :--- |
| Security & Privacy (`audit-security`) | `security-audit` | 0 | 1 | 4 | 5 | Good (1 High leak) |
| SwiftUI Perf & Clean Code (`audit-swift-perf`) | `guide-swiftui-performance-audit`, `swift-clean-review` | 3 | 5 | 5 | 2 | Needs Hotspot Fixes |
| Accessibility & Color (`audit-a11y-color`) | `a11y-audit`, `color-audit` | 3 | 6 | 5 | 3 | Needs Focus & Contrast Fixes |
| Typography & Layout (`audit-type-layout`) | `type-audit`, `layout-audit` | 3 | 4 | 4 | 3 | Needs TV 10-ft & Token Fixes |
| Components & Flows (`audit-comp-flow`) | `component-audit`, `flow-audit` | 2 | 7 | 9 | 6 | Needs Dead-End & IA Fixes |
| Design, Score & Motion (`audit-design-motion`) | `design-audit`, `design-score`, `review-animations` | 2 | 5 | 5 | 4 | **Block** (7.4/10) |
| **Raw Total (all reports)** | **12 skills** | **13** | **28** | **32** | **23** | 96 items |
| **Deduplicated Unique Findings** | **12 skills** | **11** | **24** | **28** | **19** | **82 unique issues** |

> **Deduplication note:** Overlapping findings reported by multiple auditors (cross-surface palette fragmentation, `AnimatedListeningText` 30 Hz mask, missing `prefers-reduced-motion`, stripped `:focus-visible` outlines, `KaraokeView` bypassing design system, raw `.onTapGesture` controls, ad-hoc `.white.opacity(...)` text, `NotchTransportButton` states, and hardcoded `ws://` in `WebRemote/index.html`) are merged once at their **highest** reported severity.

### 12-Dimension Design Score Card (`audit-design-motion`)

**Overall Design Score: 7.4 / 10 — Good** *(Motion Verdict: **Block** until top 5 fixes land → projected **8.7+ / 10**)*

| Dimension | Score | Bar | Summary |
| :--- | :---: | :---: | :--- |
| Color System | 6/10 | `######....` | Mac `#0B0B0D`+`#FB4A62` clashes with WebRemote `#0B0B10`+`#D11A34`, TV `#12100D`+`#D9A192`, Landing `#0B0807`+`#E0814C`. |
| Typography | 8/10 | `########..` | Consistent SF Pro / `.kres()` scale, `monospacedDigit()` on timers, touch `Dynamic Type` scaling in lyrics/buttons. |
| Layout & Spacing | 8/10 | `########..` | Clean 4pt spacing/radius tokens in `RushTheme.swift:44-60`; solid `NowPlayingLayout` responsive tiers (adoption gap noted below). |
| Components | 7/10 | `#######...` | Great `RustGlassInnerButton`/`RushButtonStyle` primitives, but `KaraokeView` & `NotchTransportButton` bypass them. |
| Accessibility | 7/10 | `#######...` | Strong VoiceOver labels, `Increase Contrast` floors, keyboard focus on droplet slider; weak `prefers-reduced-motion` on web/TV/docs & missing hover gating. |
| Visual Hierarchy | 8/10 | `########..` | Clear receding obsidian base, hero artwork prominence, hairline dividers. |
| Interaction | 7/10 | `#######...` | Tactile droplet slider & rubber-band physics, but inconsistent press scale (`1.06` swell vs `0.97` shrink) and bouncy keyboard-triggered QuickSearch. |
| Responsiveness | 8/10 | `########..` | 4-tier `PlayerBarLayoutTier`, stacked narrow `ImmersiveNowPlayingView`, `ViewThatFits` lyric footer. |
| Visual Polish | 8/10 | `########..` | Exceptional optical bevel/specular rim/dark-turn engineering in `RustGlassEngine.swift`. |
| Performance UX | 6/10 | `######....` | Animated `TimelineView` + gradient mask per frame in `QuickSearchOverlay`, `blur(36)` in `HowToUsePage`, layout-prop transitions in `tv.html`. |
| IA & Flows | 8/10 | `########..` | Clean Settings categorization, search, and interactive 12-topic `HowToUsePage`. |
| Platform | 8/10 | `########..` | Native macOS traffic-light clearance, static-envelope Notch panel, RTL `layoutDirection` discipline. |

**Top 5 Highest-Impact Design Improvements:**
1. **[Critical]** Unify brand palette & accent tokens across Mac (`#0B0B0D`/`#FB4A62`), WebRemote (`#0B0B10`/`#D11A34`), TV (`#12100D`/`#D9A192`), and Landing (`#0B0807`/`#E0814C`).
2. **[Critical]** Remove/instantize the 0.44s bouncy droplet-morph open animation and 80ms focus delay on `QuickSearchOverlay`.
3. **[Critical/High]** Replace `AnimatedListeningText`'s 30fps `TimelineView` + per-frame `LinearGradient.mask`, and remove `blur(36)` inside `HowToUsePage` `TimelineView`.
4. **[High]** Add `@media (prefers-reduced-motion: reduce)` and `@media (hover: hover) and (pointer: fine)` across `WebRemote/index.html`, `WebRemote/tv.html`, and `docs/index.html`, and replace layout-property transitions in `tv.html` with `transform`/`opacity`.
5. **[High]** Migrate `KaraokeView.swift` off `.ultraThinMaterial` + raw `1pt` borders + `.buttonStyle(.plain)` to `rustGlassMaterial` + `RushTheme.hairline` + `RushButtonStyle`, and unify press-feedback polarity (`0.97` shrink vs `1.06` swell).

---

## 2. Master Summary Table — ALL Critical & High Issues (11 Critical, 24 High)

| Severity | Domain | Skill(s) | `path:line` | Risk | Concrete Fix |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Critical** | Perf / Motion | `guide-swiftui-performance-audit`, `review-animations` | `Sources/KresUI/Mac/QuickSearchOverlay.swift:1023-1055` | Always-on 30 Hz `TimelineView` with no `paused:` condition rebuilds two `ForEach` trees + `LinearGradient.mask` every frame (CPU/frame drops). | Gate with `paused: !isActive`, render a single `Text` with GPU opacity pulse (`0.72 ↔ 1.0`) or `symbolEffect(.variableColor)`. |
| **Critical** | Perf | `guide-swiftui-performance-audit` | `Sources/KresUI/Mac/NotchPlayerWindow.swift:917-953` | Unscoped 4 Hz `engine.position` read invalidates entire expanded Notch player + `GeometryReader` + `formatTime` 4×/sec. | Extract `NotchScrubberView` owning `isScrubbing`/`scrubFraction` and reading `engine.position`/`duration` locally. |
| **Critical** | Perf / Clean Code | `guide-swiftui-performance-audit`, `swift-clean-review` | `Sources/KresUI/State/AppState.swift:1818-1844` | `handlePlaybackStateChanged` chains unbounded `Task.detached` awaiting `previous?.value`, leaking memory & stalling presence under slow IPC/network. | Replace task chain with a single coalescing actor or latest-value `AsyncStream` buffer/debounce. |
| **Critical** | Design / Motion | `review-animations` | `Sources/KresUI/Mac/QuickSearchOverlay.swift:329-330,363-376` | Keyboard-triggered command palette animates `maxWidth: 64→568`, `scaleEffect`, `spring(0.44, 0.74)` + `80ms` focus delay. | Instant open/close (`0ms` or opacity only) with immediate `isSearchFocused = true`. |
| **Critical** | Design / Color | `design-audit`, `color-audit` | `RushTheme.swift:10-13,80`, `WebRemote/index.html:11,16`, `WebRemote/tv.html:9,16`, `docs/index.html:14,18-19` | Brand drift across 4 surfaces (cool obsidian+rose vs blue+crimson vs espresso+peach vs charcoal+amber). | Standardize on one canonical neutral base + primary accent token set; keep song tinting strictly as an override. |
| **Critical** | A11y | `a11y-audit` | `WebRemote/tv.html:486-490` | `.sidebar-toggle:focus-visible` sets `outline: none`; TV D-pad/remote users lose visible focus indicator (WCAG 2.4.7). | Replace with `outline: 3px solid var(--accent); outline-offset: 3px;` and add `:focus-visible` to all TV buttons. |
| **Critical** | A11y | `a11y-audit`, `component-audit` | `WebRemote/index.html:154,202,227` | `input[type="range"]`, `.guest-field`, and `.pair-box input` strip `outline: none` with zero visible focus ring on sliders/PIN input. | Remove bare `outline: none`; add `*:focus-visible { outline: 2px solid #fff; outline-offset: 2px; }`. |
| **Critical** | A11y / Color | `a11y-audit`, `color-audit` | `Sources/KresUI/Shared/Theme/RushButtonStyle.swift:72,80` | Prominent destructive button puts `#FFF` text on raw `#FF453A` (**3.41:1**, fails WCAG AA 4.5:1 for normal text). | Add `RushTheme.destructiveFill` darkened to ≥4.6:1 (e.g. `#C92A22`, ~5.6:1 with `#FFF`). |
| **Critical** | Type / Layout | `type-audit` | `WebRemote/tv.html:320,346,444,546-748` | TV sidebar/dock chrome uses fixed `12px–13.5px` sizes far below 10-foot viewing minimums (~23–29pt at 1080p). | Scale secondary TV chrome with `clamp(16px, 1.4vw, 28px)` (queue/sidebar titles `clamp(18px, 1.5vw, 30px)`). |
| **Critical** | Type / Layout | `layout-audit` | `WebRemote/tv.html:24,126,134,185,196,215-261,738-739` | All `clamp()` ceilings saturate at ≤1080p (zero 4K scaling; active lyric caps at `56px`, `.lyrics-window` at `980px`). | Raise `clamp()` ceilings (e.g. active lyric `clamp(32px, 4.2vw, 96px)`, `.lyrics-window { max-width: min(86vw, 1800px); }`). |
| **Critical** | Layout | `layout-audit` | `Sources/KresUI/Shared/Player/KaraokeView.swift:175,224-233` | `.fixedSize(horizontal: true, vertical: true)` defeats `ViewThatFits(in: .horizontal)`, causing clipping/overflow on compact widths. | Change to `.fixedSize(horizontal: false, vertical: true)` so `ViewThatFits` measures container width. |
| **Critical** | Flows | `flow-audit` | `Sources/KresUI/Shared/Settings/SupportPage.swift:166-195` | 5 feature cards route to the **wrong** Settings pages (`macbook→.general`, `magnifyingglass`/`shazam→.shortcuts`, `pawprint→.appearance`, `hand.tap→.playback`). | Map: `macbook→.notch`, `magnifyingglass`/`shazam.logo.fill→.quickSearch`, `pawprint→.desktopPet`, `hand.tap→.miniPlayer`. |
| **Critical** | Flows | `flow-audit` | `Sources/KresUI/Mac/QuickSearchOverlay.swift:925-968` | `SongRecognition` `.failed` state only shows "Try Again" & dismiss — loops forever on denied mic permission or invalid proxy/AudD token. | Surface typed failure reasons with targeted CTAs: "Open Settings…" (`.quickSearch`), "Open Privacy Settings", and "Try Again". |
| **High** | Security | `security-audit` | `SubsonicClient.swift:127-148,167-177,283-305`, `AppState.swift:811`, `RemoteControlServer.swift:128-156`, `RemoteControlServer+Party.swift:92-100`, `DiscordIPCClient.swift:267` | Subsonic auth params (`u`, `t`, `s` = username, salt, salted MD5 hash) inside `Track.artworkURL` leak over LAN WebSockets (Party/TV) and Discord RPC. | Strip `u`, `t`, `s` (return `nil` or serve via opaque local proxy URL) for `track.isSubsonicTrack` in remote snapshots, `songPayload`, and Discord `large_image`. |
| **High** | Clean Code | `swift-clean-review` | `AppState.swift` (1,858 LOC), `DualDeckAudioEngine.swift` (1,701 LOC), `SettingsPages.swift` (1,574), `RootSplitView.swift` (1,454), `FloatingGlassPlayerBar.swift` (1,330), `RemoteControlServer.swift` (1,136), `NotchPlayerWindow.swift` (1,123), `ImmersiveNowPlayingView.swift` (1,090), `AudioDSPProcessor.swift` (1,056) | 9 God files (>1,050 LOC) violate SRP and amplify merge/regression/invalidation risk. | Split `AppState` into focused `@Observable` stores, `DualDeckAudioEngine` into queue/crossfade/fader controllers, and `SettingsPages` into per-page files. |
| **High** | Perf | `guide-swiftui-performance-audit` | `Sources/KresUI/Shared/Player/ImmersiveNowPlayingView.swift:288-289`, `DualDeckAudioEngine.swift:1632-1634` | Inline `engine.liveSampleRateHz` read + formatting inside 1,090-line body invalidates entire immersive player on format/rate changes. | Extract `AudioQualityPillView` child and precompute display strings on `LiveAudioFormat`. |
| **High** | Clean Code | `swift-clean-review` | `AppState.swift` (19×), `RustCoreBridge.swift` (13×), `ScrobbleService.swift` (10×), `RemoteControlServer.swift` (8×), `AudioDSPProcessor.swift` (4×), `DualDeckAudioEngine.swift` (4×) | 58+ silent `try?` sites swallow real I/O, FFI, IPC, and decoding failures without logging or user feedback. | Log errors via `os.Logger` with context; surface user-facing error states on library/playlist/FFI failures. |
| **High** | Clean Code | `swift-clean-review` | `ScrobbleService.swift:115-267,278-370`, `RemoteControlServer.swift:578-689`, `RootSplitView.swift:87-311` | Oversized functions (93–225 lines) and parameter bloat (10 params on `onPlaybackStateChanged`). | Introduce `ScrobbleConfig`/`PlaybackSnapshot` structs, extract route handlers, and decompose `RootSplitView.body`. |
| **High** | Perf | `guide-swiftui-performance-audit` | `Sources/KresUI/Shared/Player/WordSyncedLyricsView.swift:588-597` | 10 Hz `TimelineView` polls `interpolatedPosition(at:)` + binary search continuously alongside 60 fps `LiveLyricLine`. | Schedule a single one-shot wake/task for `nextLine.startMs - currentMs` (rescheduled on seek/pause/offset/rate). |
| **High** | Motion / Perf | `review-animations` | `Sources/KresUI/Shared/Settings/HowToUsePage.swift:427,511` | Live `Circle().blur(radius: 36)` inside 30 Hz `TimelineView` re-composites heavy blur 30×/sec in Settings. | Replace live `blur(36)` with a static `RadialGradient`. |
| **High** | Motion / Perf | `review-animations` | `WebRemote/tv.html:69,275,483,519` | Animates layout properties (`width`/`gap`/`padding`/`left`/`max-height`), causing layout+paint every frame on low-power Smart TVs. | Replace with GPU-composited `transform: translateX()/translateY()` + `opacity`. |
| **High** | Motion / A11y | `review-animations`, `a11y-audit` | `WebRemote/tv.html`, `docs/index.html`, `WebRemote/index.html:132,175,198` | Missing global `@media (prefers-reduced-motion: reduce)` on TV/docs (partial on WebRemote) and ungated `:hover` transforms on touch. | Add global reduced-motion rules and wrap hover transforms in `@media (hover: hover) and (pointer: fine)`. |
| **High** | A11y | `a11y-audit` | `WebRemote/index.html:269,273,278-282,287` | Icon-only transport buttons rely on `title=` instead of `aria-label=`; `seekSlider`/`volSlider` lack accessible labels/value text. | Add dynamic `aria-label` on buttons and `aria-label`/`aria-valuetext` on range sliders. |
| **High** | A11y / Color | `a11y-audit`, `color-audit` | `WebRemote/tv.html:16,208,219` | `--dim` (`0.34` = **2.95:1**), `.lyric-line.past` (`0.32` = **2.87:1**), and inactive `.lyric-line` (`0.36` = **3.32:1**) fail contrast. | Raise `--dim` & `.lyric-line.past` to ≥`0.55` (~5.8:1), inactive `.lyric-line` to ≥`0.62` (~7.0:1). |
| **High** | Design / A11y | `design-audit`, `a11y-audit`, `component-audit` | `Sources/KresUI/Shared/Player/KaraokeView.swift:131,158-205` | Bypasses design system: raw `.ultraThinMaterial` ignoring `reduceTransparency`, `1pt` borders vs `RushTheme.hairline`, `.buttonStyle(.plain)` play button. | Migrate to `.rustGlassMaterial(.thick, ...)`, `RushTheme.hairline`, `reduceTransparency` fallback, and `RushButtonStyle(.prominent)`. |
| **High** | Design | `design-audit` | `RustGlassEngine.swift:491` vs `RushTheme.swift:166,180`, `RushButtonStyle.swift:62` | Contradictory press polarity: `RustGlassInnerButtonStyle` *swells* (`1.06`) while `RushPressStyle`/`RushButtonStyle` *shrink* (`0.97`). | Standardize on `0.97` press shrink across adjacent controls (reserve `1.03` strictly for floating droplets if desired). |
| **High** | A11y | `a11y-audit`, `component-audit` | `QuickSearchOverlay.swift:482,506`, `NotchPlayerWindow.swift:872` | Raw `.onTapGesture` on artwork/title/artist lacks `Button` semantics, VoiceOver `.isButton` trait, and keyboard activation. | Convert to `Button` with `.buttonStyle(.plain)` + `.accessibilityLabel("Open KresMusic")`. |
| **High** | A11y | `a11y-audit` | `docs/index.html` | Zero `:focus` / `:focus-visible` styles on landing page CTAs and footer links. | Add `a:focus-visible, summary:focus-visible { outline: 2px solid var(--amber-soft); outline-offset: 3px; border-radius: 6px; }`. |
| **High** | Type | `type-audit` | `HowToUsePage.swift` (16×), `FloatingGlassPlayerBar.swift` (7×), `RootSplitView.swift` (6×), `NotchPlayerWindow.swift` (4×), `ImmersiveNowPlayingView.swift` (2×), `QuickSearchOverlay.swift:824`, `SettingsView.swift:558` | 37 sub-11pt text occurrences (down to `9.0pt`) below Apple HIG macOS floor and cramped on iOS. | Floor body/label/badge text at `11pt` (`.kres(11, ...)`). |
| **High** | Type | `type-audit` | `Sources/KresUI/` (113× `.system(size:)` in 12 files) | 113 hardcoded `.system(size:)` calls bypass iOS Dynamic Type (unlike `Font.kres(_:)`). | Migrate UI text calls from `.system(size:)` to `.kres(...)`; keep fixed sizes only for SF Symbols/canvas artwork. |
| **High** | Layout | `layout-audit` | `HowToUsePage.swift:487` (`560`), `RootSplitView.swift:1293` (`340`), `PartyView.swift:479` (`320`), `FloatingGlassPlayerBar.swift:779` (`296`), `ImmersiveNowPlayingView.swift:359` (`280`), `SettingsPages.swift:732,1183`, `AlbumImportSheet.swift:199` | 28 fixed-width frames ≥100pt risk clipping on narrow Mac split panes and compact iPhones. | Replace with `frame(maxWidth: ..., idealWidth: ...)` or adaptive stacking (`SideOrBelow`/`FieldRow`). |
| **High** | Type / Layout | `type-audit`, `layout-audit` | `WebRemote/index.html:75,145,151,191-192,208-209,333,527` | 6× `11px` mobile text plus sub-44px tap targets (`.q-del` `30×30`, `.drag-handle` `32×32`, `.btn-sm` `42×42`). | Bump `11px` text to `12px`; expand hit areas to `44×44px`. |
| **High** | Flows / IA | `flow-audit` | `Sources/KresUI/Shared/Settings/SettingsView.swift:223-226` | `visiblePages` hides `isLocked` pages (`.remote`, `.connections`), making `SignInNotice` unreachable & hiding Subsonic from guests. | Stop filtering out `isLocked` pages; allow Subsonic/Navidrome config without YouTube sign-in. |
| **High** | Flows | `flow-audit` | `Sources/KresUI/Shared/Screens/SubsonicLibraryView.swift:24-70` | Unreachable/auth error renders plain red text with no Retry/Settings CTA; empty library/search renders blank. | Show `ContentUnavailableView` with "Retry" + "Open Connections", plus explicit empty states. |
| **High** | Flows | `flow-audit` | `YouTubeLoginSheet.swift:406-435`, `RootSplitView.swift:251-260` | No re-auth banner/prompt when YouTube Music cookies expire after initial sign-in. | Add `AppState.sessionExpired` surfaced as persistent notice with "Sign In Again" button opening `YouTubeLoginSheet`. |
| **High** | Components / Layout | `component-audit`, `layout-audit` | `Sources/KresUI/Shared/Components/FirstLaunchTermsSheet.swift:66-100` | Hardcoded `.frame(width: 540)` without `ScrollView`/`.sheetSize`; no `.defaultAction`; double-padded button. | Use `.sheetSize(width: 540)` + `ScrollView`, add `.keyboardShortcut(.defaultAction)` when agreed, remove extra padding. |
| **High** | Flows | `flow-audit` | `Sources/KresUI/Shared/Screens/AlbumImportSheet.swift:62-120` | `phase == .link` renders blank `Color.clear`; private Spotify link error lacks inline "Import CSV / M3U File…" CTA. | Add instructional empty state for `.link` and inline file-import recovery button next to Spotify errors. |
| **High** | Flows / Components | `flow-audit`, `component-audit` | `Sources/KresUI/Shared/Screens/PartyView.swift:3-145` | `RunningParty` diverges from `PartyPageView` (missing New QR, Copy Code, Smart TV URL, Queue); Start Party enabled with no Wi-Fi. | Unify shared party QR/status components, warn/disable without Wi-Fi, add error banner for `startParty()` failures. |
| **High** | Flows | `flow-audit` | `WebRemote/tv.html:1330-1395` | `ws.onclose` always shows "Waiting for Party Mode…" and retries every 3s even on invalid/rotated `?tv=` token. | Distinguish auth rejection vs network disconnect, add "Retry Now" button and offline indicator. |

---

## 3. Detailed Findings by Domain

### 3.1 Security & Privacy (`audit-security` — `security-audit`)
**Counts:** 0 Critical · 1 High · 4 Medium · 5 Low · 1 Verified Clean

- **High — Subsonic/Navidrome auth tokens leak via `Track.artworkURL`** (`SubsonicClient.swift:127-148,167-177,283-305`, `AppState.swift:811`, `RemoteControlServer.swift:128-156`, `RemoteControlServer+Party.swift:92-100`, `DiscordIPCClient.swift:267`).
  - `coverArtURL` embeds `u=<user>&t=<md5(pass+salt)>&s=<salt>`; `ArtworkURLHelper.upgrade` leaves non-Google URLs intact, broadcasting credentials over LAN WebSockets and to Discord RPC.
  - **Fix:** Strip `u`/`t`/`s` (return `nil` or local opaque proxy URL) for `track.isSubsonicTrack` before emitting remote/party/Discord payloads.
- **Medium — `KeychainStore.saveData` unencoded temp filename** (`Sources/RushCore/Auth/KeychainStore.swift:41-47`).
  - Line 42 uses raw `account` in `".\(account).tmp-\(UUID().uuidString)"` instead of the percent-encoded name used by `fileURL(forAccount:)`.
  - **Fix:** Compute `safeName` once (percent-encoded or SHA-256) and assert `standardizedFileURL` stays under `directoryURL`.
- **Medium — Plaintext credentials on disk lack backup exclusion** (`KeychainStore.swift:8-63`, `SubsonicClient.swift:36-51`, `AppState.swift:451-495`, `RustCoreBridge.swift:6-22`).
  - `0600` files in `Application Support/KresMusic/credentials/` (`0700`) are readable by same-UID processes and not excluded from Time Machine/cloud backups.
  - **Fix:** Set `isExcludedFromBackup = true`, open with `O_NOFOLLOW`, and consider native Keychain under Developer ID signing.
- **Medium — Subsonic allows cleartext `http://` to remote hosts** (`SubsonicClient.swift:26-32,127-148`).
  - **Fix:** Require `https://` for non-loopback/non-LAN hosts (or require explicit confirmation warning).
- **Medium — RemoteControlServer CSP `'unsafe-inline'`, plaintext LAN, and TV `?tv=` token in URL query** (`RemoteControlServer.swift:107,421-452`, `WebRemote/tv.html:1032-1042`, `AppState+Party.swift:26`).
  - **Fix:** Switch `partyTVLink` to `#tv=` fragment and clear via `history.replaceState` in `tv.html`; long-term move inline scripts out to drop `'unsafe-inline'`.
- **Low (5):**
  1. Unbounded reads / missing explicit XML entity flag: `PlaylistFileImport.swift:97,396-403` (add 10 MB cap + `shouldResolveExternalEntities = false`), `RangeProxyServer.swift:415-420` (cap/stream `200` fallback), `rust/crates/kres-library/src/lib.rs:43-76` (max download byte cap).
  2. Internal `subsonic:`/`local:` IDs leaked to `api-lyrics.simpmusic.org`: `LyricsRepository.swift:265-275`, `rust/crates/kres-lyrics/src/lib.rs:480-488`. Skip both prefixes in Swift & Rust.
  3. `kres-library::delete_download` (`rust/crates/kres-library/src/lib.rs:124-134`) lacks canonicalized path containment + non-symlink check before `remove_file`.
  4. Cloudflare Worker `recognize-proxy` (`workers/recognize-proxy/src/index.js:52-76,127-137`): in-memory `ipHits` resets per isolate; live `/health` still returns `tokenValidFormat:false` (manual owner action: `wrangler secret put AUDD_API_TOKEN`).
  5. Minor hardening: reject unmasked WS client frames (`RemoteControlServer.swift:661-662`, RFC 6455 §5.1); add loopback conn cap/header timeout in `RangeProxyServer`; fix hardcoded `ws://` for guest WS (`WebRemote/index.html:1029` / line 728); remove unused `escapeHtml` (`index.html:591`).
- **Verified Clean:** `Host`/`Origin` DNS-rebinding & CSRF checks, 64-conn cap, 5s header timeout, 30 msg/s WS rate limit, constant-time TV token comparison, `detachWebSocketForDrain`, WebRemote DOM XSS hygiene (`textContent`/`safeArtURL`/`</` escaping), fail-closed proxy in `AppNetwork`/`kres-net`, `DiscordIPCClient` `lstat`+UID check, `SongRecognizer.validatedProxyURL`, symlink-skipping `scan_local_folder`, inside-out signing & `NSAllowsLocalNetworking` only, `rust/deny.toml` permissive/MPL-2.0 only.

### 3.2 SwiftUI Performance & Memory (`audit-swift-perf` — `guide-swiftui-performance-audit`)
- **Critical — Unscoped 4 Hz `engine.position` in `NotchPlayerWindow.swift:917-953`.** Extract `NotchScrubberView` matching `FloatingGlassPlayerBar.swift:612`.
- **Critical — Always-on 30 Hz `TimelineView` in `QuickSearchOverlay.swift:1023-1055`.** Add `paused: !isActive` and eliminate duplicate `ForEach` mask tree.
- **Critical — Unbounded `integrationsTask` chaining in `AppState.swift:1818-1844`.** Replace with coalescing actor / latest-value `AsyncStream`.
- **High — Broad `@Observable` fan-out via `liveSampleRateHz`** (`ImmersiveNowPlayingView.swift:288-289`, `DualDeckAudioEngine.swift:1632-1634`). Extract `AudioQualityPillView`.
- **High — 10 Hz `TimelineView` polling in `WordSyncedLyricsView.swift:588-597`.** Replace with one-shot wake scheduled at `nextLine.startMs - currentMs`.
- **Medium — Repeated `JSONDecoder`/`JSONEncoder` allocations** (`AppState.swift:626,727,1552-1553`, `RustCoreBridge.swift:113,122`, `AudioDSPProcessor.swift:158,168`, `ScrobbleService.swift:590,598`). Reuse static instances.
- **Medium — Unstable `ForEach` IDs (`\.offset`/`\.self`)** (`LibraryAndPlaylistView.swift:374,790`, `PartyStage.swift:174`, `WordSyncedLyricsView.swift:112,644`). Switch to stable composite IDs like `QueueEntry` (`FloatingGlassPlayerBar.swift:31`).
- **Medium — Unnecessary `GeometryReader`** (`FloatingGlassPlayerBar.swift:120`, `RootSplitView.swift:398,1020`). Prefer `.onGeometryChange` + `@State`.
- **Low — `PartyStageWindow.swift:64` 5 Hz `Timer.scheduledTimer`.** Confirm invalidation on close/hide and consider event-driven push.
- **Verified Strong:** Zero silent `catch {}` blocks; `FloatingGlassPlayerBar` & `ImmersiveNowPlayingView` isolate position scrubbers; O(log N) lyric binary search; `ImageCache` buckets pixel sizes & caps bitmaps at 128 MB.

### 3.3 Accessibility & Color Contrast (`audit-a11y-color` — `a11y-audit`, `color-audit`)
**Baseline SwiftUI counts:** `accessibilityLabel`: 71, `accessibilityHint`: 4, `accessibilityAddTraits`: 73, `accessibilityReduceMotion`: 44, `accessibilityReduceTransparency`: 22, `accessibilityDifferentiateWithoutColor`: 0, `onExitCommand`: 0, `.onTapGesture`: 15, `.buttonStyle(.plain)`: 43.

**Key Computed Contrast Failures (WCAG 2.2 + APCA):**
- `RushButtonStyle` `#FFF` on `destructive` (`#FF453A`): **3.41:1 (FAIL <18pt)** → add `destructiveFill` (~5.6:1).
- KresUI `#FFF` on `playingAccent` (`#FB4A62`): **3.36:1 (FAIL <18pt)** (protected on accent buttons via `accentFill`, ensure any new fill uses `accentFill`).
- `WebRemote/tv.html` `--dim` (`#f8f6f4 0.34`): **2.95:1 (FAIL)**; `.lyric-line.past` (`white 0.32`): **2.87:1 (FAIL)**; inactive `.lyric-line` (`0.36`): **3.32:1 (AA-lg only)**.
- `QuickSearchOverlay.swift:712` decorative icon (`white 0.32`): **2.82:1** (already `.accessibilityHidden(true)`).
- **Strong pairs:** `primaryText` (`19.66:1`), `secondaryText` (`10.21:1`), `tertiaryText` (`7.73:1` / `7.47:1`), `WebRemote` `--accent` w/ white (`5.37:1`), `docs` `btn-primary` (`6.88:1`), `docs` `btn-support` (`12.91:1`).

**Additional Medium/Low Items:**
- **Medium:** Color-only/unlabeled status icons in `AlbumImportSheet.swift:167-174` (add `.accessibilityLabel`).
- **Medium:** 64 direct `foregroundStyle(appState.accent / playingAccent / destructive)` usages (e.g. `AudioLabsSheet.swift:318`) — add `ArtworkPalette.accentText` enforcing ≥4.5:1 against `#161619`.
- **Medium:** Ad-hoc `.white.opacity(0.42–0.58)` text drifting below `RushTheme.tertiaryText` (`0.62`) in `QuickSearchOverlay.swift:584`, `NotchPlayerWindow.swift:894,919,957`, `SettingsView.swift:360,400,408,489,522,548`, `HowToUsePage.swift:137`, `SupportPage.swift:95`, `TrackInfoSheet.swift:49`, `SubsonicLibraryView.swift:175`.
- **Medium:** Small touch targets on `KaraokeView.swift:153` and `HowToUsePage.swift:83` (add `.fingerSized()` + `.isSelected` trait).
- **Medium:** Thin `accessibilityHint` coverage (4 total) & 0 `onExitCommand`.
- **Low:** Duplicate `white.opacity(...)` literals (`0.68`: 20×, `0.65`: 15×, `0.76`: 16×, `0.75`: 13×, `0.78`: 12×, `0.8`: 12×) — consolidate onto `RushTheme` tokens.

### 3.4 Typography & Layout (`audit-type-layout` — `type-audit`, `layout-audit`)
**Key Metrics:** 330 hardcoded SwiftUI font calls (`217× .kres`, `113× .system(size:)`, 27 unique sizes, 0 direct semantic `.font(.body/.title)`), 0 light/thin/ultraLight weights (good!), 37 sub-11pt occurrences, 23× `.monospacedDigit()`, **300/548 (54.7%)** spacing literals off 4pt grid, only 6 uses of `RushTheme.space*`/`radius*` tokens, 17 unique corner radii, 0 external web fonts (good!).

- **Critical:** TV 10-foot sizing (`12–13.5px` secondary chrome) + `clamp()` saturation at ≤1080p in `WebRemote/tv.html`; `KaraokeView.swift:175` `.fixedSize(horizontal: true)` defeating `ViewThatFits`.
- **High:** 37 sub-11pt SwiftUI text instances; 113 `.system(size:)` bypassing iOS Dynamic Type; 28 fixed-width frames ≥100pt; `WebRemote/index.html` 6× `11px` text & sub-44px tap targets.
- **Medium:**
  - Consolidate 27 font sizes → 9-step scale (`11, 12, 13, 14, 15, 17, 20, 24, 28` + display), eliminate `.5pt` drift, adopt `RushTheme` 4pt spacing/radius tokens.
  - Add `.monospacedDigit()` to live numeric readouts in `SettingsPages.swift:612,702,761,1049,1057,1065` & `LibraryAndPlaylistView.swift:502`.
  - Add subtle `.lineSpacing(2..4)` for multi-line Thai/CJK text blocks (0 occurrences currently).
  - Raise `WebRemote/tv.html` sidebar collapse breakpoint from `≤780px` to `≤960px` and add `max-height: 760px` vertical tightening.
- **Low:** `docs/index.html` add `@media (max-width: 480px)` for `.stats` grid & `tabular-nums` on `.stat strong`; align `WebRemote/index.html` font fallback stack to include `"Noto Sans Thai"`; optional `max-width: min(520px, 94vw)` comfort scaling on `index.html`.

### 3.5 Components & User Flows (`audit-comp-flow` — `component-audit`, `flow-audit`)
- **Critical:** `SupportPage.swift:166-195` misroutes 5 cards; `QuickSearchOverlay.swift:925-968` Song Recognition failure loops without Settings/Privacy CTAs.
- **High:** `SettingsView` hides `isLocked` pages; `SubsonicLibraryView` error dead-end & blank empty state; missing expired-cookie re-auth banner; `FirstLaunchTermsSheet` layout/padding/`.defaultAction`; `AlbumImportSheet` blank `.link` state & missing CSV/M3U recovery CTA; `PartyView` `RunningParty` parity & no-Wi-Fi start; `WebRemote/tv.html` token-expiry vs retry confusion.
- **Medium (9):**
  1. 43 `.buttonStyle(.plain)` buttons bypass hover/pressed/focus (`HowToUsePage`, `KaraokeView`, `QuickSearchOverlay`, `NotchTransportButton`, `SubsonicLibraryView`, `SettingsDisclosure`).
  2. Missing focus ring on `SettingsField` (`SettingsComponents.swift:355-390`) & `WebRemote/index.html` controls.
  3. 4 divergent text-field styles (Form Quality Score: 6/10) — standardize on `SettingsField`/`RushTextField`.
  4. `WebRemote/index.html:1085-1107` PIN submit lacks loading/disabled state and pops `#pairCard` on transient LAN blips.
  5. No `appState.requestedSettingsPage: SettingsPage?` deep-link helper (`SettingsView.swift:214-280`).
  6. `SetupAssistantSheet.swift:72-108` fixed `.frame(520×420)` without `.sheetSize`; `Skip` lacks hover/confirmation.
  7. `HowToUsePage.swift:156-163` routes `.partyMode`/`.tvKaraoke` to `.remote` instead of `.party`.
  8. `NotchTransportButton` (`NotchPlayerWindow.swift:1044-1072`) lacks pressed/disabled/loading states.
  9. `SubsonicSettingsGroup` (`SubsonicLibraryView.swift:343-438`) lacks inline URL validation & "Edit…" action.
- **Low (6):** Raw `.onTapGesture` on QuickSearch/Notch; `HowToUsePage.swift:139` fixed `.frame(height: 30)`; `ActionNoticeView` no manual dismiss/retry; `WebRemote/index.html:728` hardcoded `ws://`; `TrackRowView.swift:186-198` hover-only Like heart invisible to keyboard users; `PartyView.swift:430` uses `.orange` instead of `RushTheme.destructive`.

### 3.6 Design Craft & Motion/Animations (`audit-design-motion` — `design-audit`, `design-score`, `review-animations`)
- **Design Audit (non-duplicated):**
  - **Medium:** `RushTheme.swift:5,16-22` comment claims "Zero gradient backgrounds anywhere" while defining `stageBackdrop` `LinearGradient`.
  - **Medium:** `NotchPlayerWindow.swift:489` collapsed non-notch `.opacity(0.01)` compositor hack (prefer `0.0` + `allowsHitTesting` or order out).
  - **Low:** `docs/index.html:58,73` unnecessary `backdrop-filter: blur(18px)` over static dark cards.
  - **Low:** `HowToUsePage.swift:95,112-116` uses `scaleEffect(0.66)` on vector scenes & `.buttonStyle(.plain)` filter bar.
- **Motion / `review-animations` Findings (non-duplicated):**
  - `NotchPlayerWindow.swift:1049-1050`: `NotchTransportButton` `1.12×` hover + `.spring(0.20, 0.65)` with no `reduceMotion` → cap at `1.04×` using `RustGlassTuning.snap(reduceMotion:)`.
  - `NotchPlayerWindow.swift:928-941`: abrupt scrubber height `3.5→6` jump → animate gently via `scaleEffect(y:)`.
  - `ImmersiveNowPlayingView.swift:653`: non-cancelable `DispatchQueue.main.asyncAfter(0.14)` `artworkPulse` → cancelable `Task` or `withAnimation` completion.
  - `ArtworkMeshBackdrop.swift:28-29`: slow `0.65s` palette ease & decorative `1.0s` `isPlaying` wobble → crisp `0.35s–0.45s` crossfade, drop wobble.
  - `WebRemote/index.html:19`: overshooting `--spring: cubic-bezier(0.22, 1.32, 0.36, 1)` (`0.42s–0.55s`) on routine taps → `--ease-out: cubic-bezier(0.23, 1, 0.32, 1)` under `220–300ms`.
  - `WebRemote/index.html:37`: non-composited `transition: background-image 0.8s ease` → dual-layer `opacity` crossfade.

### 3.7 Swift Clean Code & Architecture (`audit-swift-perf` — `swift-clean-review`)
- **High:** 9 God files (>1,050 LOC), 58+ silent `try?` calls, oversized functions (`ScrobbleService.onPlaybackStateChanged` 153 LOC/10 params, `flushPendingScrobbles` 93 LOC, `RemoteControlServer.dispatchHTTP` 112 LOC, `RootSplitView.body` 225 LOC).
- **Medium — `@unchecked Sendable` & `nonisolated(unsafe)` (15 occurrences):**
  - `AudioDSPProcessor.swift:185,191,566,632` (`CompiledTapConfig` raw `UnsafeMutableBufferPointer<Float>` deallocated in `deinit` — document invariants & ensure off-RT retirement).
  - `WordSyncedLyricsView.swift:66` (`nonisolated(unsafe) let session`).
  - `RustCoreBridge.swift:7` (`KeychainSecretStore`), `ImageCache.swift:5` (`MemoryImageStore` — thread-safe `NSCache`, document invariant).
- **Medium — Force-unwrapped `URL(string:)!`:** `YouTubeLoginSheet.swift:690` (runtime dynamic constant), plus static `URL(string:)!` in `ScrobbleService.swift:53-54`, `SupportLinks.swift:10,13,16`, `SupportPage.swift:11-13`, `FirstLaunchTermsSheet.swift:11-13`, `MovingCover.swift:14`, `UpdateChecker.swift:20`.
- **Low:** Duplicated legal URL constants in `SupportPage.swift:11-13` & `FirstLaunchTermsSheet.swift:11-13` (consolidate in `SupportLinks`); singleton-heavy test suite (`7,805 LOC`) — expand `DualDeckAudioEngine.init(streams:)` DI pattern to `AppState` & `ScrobbleService`.

---

## 4. Deduplicated Action Roadmap

### Quick Wins (< 1 hour each)
1. **Fix `SupportPage.swift:166-195`** — map all 5 feature cards to their real Settings pages.
2. **Strip Subsonic auth tokens (`u`/`t`/`s`)** from `RemotePlaybackSnapshot`, `songPayload`, and Discord `large_image`.
3. **Add `:focus-visible` outlines** in `WebRemote/tv.html`, `WebRemote/index.html`, and `docs/index.html` + `aria-label` on WebRemote transport buttons/sliders.
4. **Add `@media (prefers-reduced-motion: reduce)`** and `@media (hover: hover) and (pointer: fine)` to `tv.html`, `docs/index.html`, and `WebRemote/index.html`.
5. **Fix `RushTheme.destructiveFill` (≥4.6:1)** in `RushButtonStyle.swift` and bump `tv.html` `--dim`/`.lyric-line.past` to `0.55–0.62`.
6. **Instantize `QuickSearchOverlay` open/close**, add `paused: !isActive` to `AnimatedListeningText`, and drop `Circle().blur(36)` in `HowToUsePage.swift:511`.
7. **Fix `KaraokeView.swift:175`** `.fixedSize(horizontal: false, vertical: true)` and add `reduceTransparency` check at `:179`.
8. **Stop hiding `isLocked` Settings pages** (`SettingsView.swift:223-226`) + add `AlbumImportSheet` status `.accessibilityLabel`s.
9. **Security hygiene:** `KeychainStore.swift` encoded temp name + `isExcludedFromBackup = true`; skip `subsonic:`/`local:` in SimpMusic lyrics; `tv.html` `#tv=` fragment + `history.replaceState`.
10. **Manual owner action:** re-set Cloudflare Worker `AUDD_API_TOKEN` via `wrangler secret put AUDD_API_TOKEN` until `/health` reports `tokenValidFormat:true`.

### Next Sprint (v1.3.x)
1. **Perf:** Extract `NotchScrubberView` (`NotchPlayerWindow.swift:917`), `AudioQualityPillView` (`ImmersiveNowPlayingView.swift:288`), replace `AppState.integrationsTask` chaining with coalescing actor/`AsyncStream`, reuse `JSONDecoder`/`JSONEncoder`, replace `10 Hz` lyric polling with one-shot wake task.
2. **Flows & Recovery:** Add `appState.requestedSettingsPage` deep-link; typed `SongRecognition` failure CTAs; `SubsonicLibraryView` Retry + empty states + URL validation/"Edit…"; `AppState.sessionExpired` re-auth banner; `AlbumImportSheet` `.link` empty state + inline CSV/M3U CTA; `WebRemote/tv.html` auth-expiry vs retry screen; `WebRemote/index.html` PIN loading state + transient reconnect badge + `ws://`/`wss://` fix.
3. **Typography & TV 10-ft:** Raise `WebRemote/tv.html` 10-ft chrome minimums + 4K `clamp()` ceilings + `≤960px` breakpoint; switch `tv.html` transitions from layout props to `transform`/`opacity`; bump `WebRemote/index.html` `11px`→`12px` & tap targets→`44×44px`; add `.monospacedDigit()` on `SettingsPages` sliders; unify `WebRemote` `--ease-out` (`220–300ms`).
4. **Design Polish:** Unify brand palette & accent tokens across all 4 surfaces; unify press-feedback polarity (`0.97` shrink); migrate `KaraokeView` to `rustGlassMaterial` + `RushTheme.hairline` + `RushButtonStyle`; convert raw `.onTapGesture` controls to `Button`; fix `FirstLaunchTermsSheet` `.sheetSize`/`ScrollView`/`.defaultAction`; unify `RunningParty` with `PartyPageView`.
5. **Security:** Enforce `https://` for remote Subsonic hosts; add 10 MB playlist cap + `shouldResolveExternalEntities = false`; cap `RangeProxyServer` `200` fallback & `kres-library` download bytes; canonicalize/non-symlink check `delete_download`; reject unmasked WS client frames.

### Major Refactors (v1.4)
1. **Decompose God objects:** Split `AppState` (`1,858 LOC`) into domain `@Observable` stores, `DualDeckAudioEngine` (`1,701 LOC`) into queue/crossfade/fader controllers, and `SettingsPages` (`1,574 LOC`) into per-page files.
2. **Eliminate silent `try?` & stabilize concurrency:** Replace 58+ silent `try?` sites with `os.Logger` + surfaced UI errors; document/harden `AudioDSPProcessor` RT buffer invariants & `CompiledTapConfig` retirement; consolidate legal URL constants in `SupportLinks` and remove force-unwrapped `URL(string:)!`.
3. **Design-system token migration:** Migrate 113 `.system(size:)` text calls to `.kres(...)` (iOS Dynamic Type), floor 37 sub-11pt labels at `11pt`, consolidate 27 font sizes → 9-step scale, migrate 300 off-4pt spacing literals onto `RushTheme.space*`/`radius*`, standardize on one `RushTextField` form component, and adopt protocol DI in tests.
4. **Drop `'unsafe-inline'` CSP** in `RemoteControlServer` by externalizing `WebRemote` inline scripts, and evaluate native Keychain storage under Developer ID signing.

---

## 5. Skills Executed & Read-Only Confirmation

**Exact 12 Skills Executed:**
1. `security-audit` (`audit-security`)
2. `a11y-audit` (`audit-a11y-color`)
3. `color-audit` (`audit-a11y-color`)
4. `type-audit` (`audit-type-layout`)
5. `layout-audit` (`audit-type-layout`)
6. `component-audit` (`audit-comp-flow`)
7. `flow-audit` (`audit-comp-flow`)
8. `design-audit` (`audit-design-motion`)
9. `design-score` (`audit-design-motion`)
10. `review-animations` (`audit-design-motion`)
11. `guide-swiftui-performance-audit` (`audit-swift-perf`)
12. `swift-clean-review` (`audit-swift-perf`)

**Read-Only Confirmation:** Zero product source, Rust, script, web, or configuration files were modified by any auditor or by `audit-lead`. The only file created by this audit workflow is this report: `docs/research/2026-12-28-full-audit-report.md`.
