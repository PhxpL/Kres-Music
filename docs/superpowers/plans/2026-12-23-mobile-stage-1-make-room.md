# Mobile Stage 1 (Make Room) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn the Mac app's screens into a shared library that also builds for iPhone and iPad, with the Mac app behaving exactly as before.

**Architecture:** `Sources/Rush` becomes a two-line program. Its code moves to a library, `KresUI`, split into `State`, `Shared`, `Mac` and `Mobile`. Shared screens reach Mac-only things through small wrappers with one version per system. A thin Xcode project in `Apps/iOS` shows the same `RootSplitView`.

**Tech Stack:** Swift 6.2, SwiftUI, Swift Testing, Swift Package Manager, XcodeGen (developer tool only), the existing Rust core. No new dependencies in the app.

**Spec:** `docs/superpowers/specs/2026-12-23-mobile-apps-design.md`, stage 1.

## Global Constraints

- macOS 26, iOS 26 and iPadOS 26 or later.
- The Mac app's look, behaviour, saved settings, sign-in and Siri actions do not change.
- Shared code is moved, not rewritten. Use `git mv`, and keep a move in its own commit.
- No phone redesign here. The phone arrangement, touch gestures, widget, calls and headphones are stage 2.
- Bundle identifier stays `com.kresmusic.player` on every system.
- All network traffic in Swift goes through `AppNetwork`.
- New visible text exists in English and all 22 languages in `Resources/Localizable.xcstrings`.
- Commit locally, never push. End commit messages with the attribution line the session gives.

## Before starting

- [ ] **Party Mode is finished and merged into the branch this starts from.** Its plan names files under `Sources/Rush`, and it changes `AppState`. If Party Mode is postponed instead, update the paths in its plan after Task 1.
- [ ] Cut `feature/mobile` from that branch, and write down the number of passing Swift tests. It is 165 before Party Mode.
- [ ] Install the iOS simulator system: `xcodebuild -downloadPlatform iOS`. This Mac has none today. It is a download of several gigabytes from Apple, so **ask the user first**. Only Task 6 needs it.
- [ ] XcodeGen is already installed here (`xcodegen --version`).
- [ ] Keep a copy of the app as it is now, to compare with: `./Scripts/bundle-app.sh && cp -R build/KresMusic.app build/Before.app`.

## Already tried in a throwaway copy

| Question | Answer |
| --- | --- |
| Does the app work as a library plus a small program? | It builds, and all 165 tests pass |
| Do the Siri actions survive? | Only after a fix to `assemble-app.sh` (Task 1). Then all 8 actions and 6 shortcuts are there |
| Can an iPhone project use this package, with the widget's special flags and the Rust core? | Yes. A small app with the engine and all languages builds for iPhone |
| Can tests reach the shared screens' code? | Yes, from a new test target |

## Review Focus

1. A shortcut someone already made with KresMusic must still run after the update. The code behind it changes module, its identifier does not. (Task 1)
2. Settings, sign-in, history and pinned playlists from the version before must still be there. (Task 1)
3. A phone must never start the remote-control server, Discord or menu bar code, even if a saved setting says they are on. (Task 2)
4. A pale album cover must still get dark text on its buttons, now that the colour rule is shared. (Task 3)
5. The first launch on a phone that has no KresMusic folder, no account and no network must show Home with a message, not close. (Task 6)

## Where files end up

| Now, in `Sources/Rush` | Then, in `Sources/KresUI` |
| --- | --- |
| `State/*` | `State/` |
| `UI/Components`, `UI/Screens`, `UI/Settings`, `UI/Sharing`, `UI/Theme`, `UI/Player`, `UI/RootSplitView.swift` | `Shared/`, same subfolders |
| `RushApp.swift`, `UI/MainWindow.swift`, `State/ShortcutManager.swift`, `State/WidgetPublisher.swift`, `UI/Player/MiniPlayerPanel.swift`, `UI/Player/DesktopLyrics.swift` | `Mac/` |

Each file in `Mac/` is wrapped in `#if os(macOS)`, and each in `Mobile/` in `#if os(iOS)`.

---

### Task 1: The app's code becomes a library

**Files:**
- Move: everything in the table above
- Create: `Sources/Rush/main.swift`, `Scripts/check-intents.sh`
- Modify: `Package.swift`, `Scripts/assemble-app.sh`, `docs/ARCHITECTURE.md`, `CONTRIBUTING.md`, `.github/workflows/ci.yml`

**Interfaces:**
- Produces: library target and product `KresUI`, depending on `RushCore`, `KresCoreBindings` and `KresShared`; `public struct RushApp: App` with `public init()` and `public var body`; test target `KresUITests` in `Tests/KresUITests`.

- [ ] **Step 1:** Write `Scripts/check-intents.sh <path of the .app>`. It reads `Contents/Resources/Metadata.appintents/extract.actionsdata` and exits 1 unless `actions` holds exactly `CurrentSongIntent`, `DesktopLyricsIntent`, `LikeSongIntent`, `NextSongIntent`, `PlayPauseIntent`, `PlaySongIntent`, `PreviousSongIntent`, `PrivateSessionIntent` and `autoShortcuts` has 6 entries. If Party Mode added actions, use the list in `build/Before.app`.
- [ ] **Step 2:** Run `./Scripts/check-intents.sh build/Before.app`. Expected: passes.
- [ ] **Step 3:** Move the files with `git mv` as in the table. Change nothing inside them except removing `@main` from `RushApp` and making it public as above.
- [ ] **Step 4:** `Sources/Rush/main.swift` is `import KresUI` and `RushApp.main()`. In `Package.swift`, the old `Rush` target's dependencies and linked frameworks go to `KresUI`, and `Rush` depends only on `KresUI`. Limit `AppKit` and `Carbon` with `.when(platforms: [.macOS])`. Add the `KresUI` product and the `KresUITests` target.
- [ ] **Step 5:** Fix `assemble-app.sh`. Swift's build folder for a module ends in `-p.build` for a program but `-t.build` for a library, so `describe_intents` must accept both, and it must be called for `KresUI` instead of `Rush`.
- [ ] **Step 6:** Run `swift build` and then `swift test`. Expected: the same number of tests pass as before starting.
- [ ] **Step 7:** Run `./Scripts/bundle-app.sh` and then `./Scripts/check-intents.sh build/KresMusic.app`. Expected: passes. Add the check to CI after a release bundle.
- [ ] **Step 8:** By hand, with the old app quit first, because both use the same data folder. Before opening the new one, make a shortcut in Apple's Shortcuts app with "Play/Pause" from the old app. Open the new app and check that the shortcut runs, the account is signed in, Replay has its history and pinned playlists are in order.
- [ ] **Step 9:** Update the paths in `docs/ARCHITECTURE.md` and `CONTRIBUTING.md`.
- [ ] **Step 10:** Commit: `refactor: move the app's screens into a shared library`.

### Task 2: What each system offers

One table in code decides which features exist, so no screen has to guess.

**Files:**
- Create: `Sources/KresUI/State/AppFeature.swift`, `Sources/KresUI/State/AppSurfaces.swift`, `Sources/KresUI/Mac/MacSurfaces.swift`, `Tests/KresUITests/AppFeatureTests.swift`
- Modify: `State/AppState.swift`, `State/KresIntents.swift`, `Shared/RootSplitView.swift`, `Shared/Settings/SettingsView.swift`, `Shared/Settings/SettingsPages.swift`

**Interfaces:**

```swift
enum AppPlatform { case mac, mobile; static let current: AppPlatform }

enum AppFeature: CaseIterable {
    case desktopLyrics, miniPlayer, menuBarControls, globalShortcuts, discord
    case phoneRemote, songNotifications, downloads, localLibrary, seeThroughWindow
    func isAvailable(on platform: AppPlatform = .current) -> Bool
}

/// Things outside the main screen that follow the player. Nil on a phone.
@MainActor protocol AppSurfaces: AnyObject {
    func start(appState: AppState)
    func lyricsChanged(appState: AppState)
    func songChanged(appState: AppState)
    func toggleMiniPlayer(appState: AppState)
}
```

`AppState` gains `static var surfaces: (any AppSurfaces)?`, set in `RushApp.init` before `AppState.shared` is first used. `SidebarDestination` and `SettingsPage` each gain `var feature: AppFeature?` and a static list filtered by it.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func theMacHasEverything() {
    #expect(AppFeature.allCases.allSatisfy { $0.isAvailable(on: .mac) })
}
@Test func aPhoneHasNoneOfTheComputerFeatures() {
    #expect(!AppFeature.allCases.contains { $0.isAvailable(on: .mobile) })
}
@Test func aPhoneLeavesOutPagesThatWouldNotWork() {
    #expect(SettingsPage.available(on: .mobile) == [.account, .general, .appearance, .playback, .lyrics, .privacy, .connections, .network])
    #expect(SettingsPage.available(on: .mac) == SettingsPage.allCases)
    #expect(SidebarDestination.pages(on: .mobile) == [.home, .explore, .search, .library, .likedMusic, .replay])
    #expect(SidebarDestination.pages(on: .mac) == [.home, .explore, .search, .library, .likedMusic, .downloads, .localLibrary, .replay])
}
@Test func aSavedSettingCannotSwitchOnTheRemoteOnAPhone() {
    #expect(!RemoteControlConfig.allowed(saved: true, on: .mobile))
    #expect(RemoteControlConfig.allowed(saved: true, on: .mac))
}
```

- [ ] **Step 2:** Run `swift test --filter KresUITests`. Expected: does not compile, `AppFeature` is missing.
- [ ] **Step 3:** Implement the types. `RemoteControlConfig.allowed(saved:on:)` is an extension in `AppFeature.swift` and returns `saved && AppFeature.phoneRemote.isAvailable(on: platform)`.
- [ ] **Step 4:** `MacSurfaces` takes over the direct calls in `AppState` to `ShortcutManager`, `PlayerCommands`, `DesktopLyricsWindow`, `MiniPlayerWindowController` and `WidgetPublisher`. The calls happen at the same moments as today.
- [ ] **Step 5:** Guard in `AppState`, using `AppFeature`: `syncRemoteServer`, `refreshDiscordStatus`, the Discord update in the playback handler, and the song-change notification. `syncRemoteServer` uses `allowed(saved:on:)`.
- [ ] **Step 6:** The sidebar lists `SidebarDestination.pages`, and Settings lists `SettingsPage.available`. Rows inside a page follow the same table: menu bar controls and song notifications (General), See-Through Window (Appearance), Desktop Lyrics (Lyrics), Discord (Connections). `DesktopLyricsIntent` and its shortcut are for the Mac only.
- [ ] **Step 7:** Run `swift test`, then bundle and run `check-intents.sh`. Expected: all pass.
- [ ] **Step 8:** By hand on the Mac: toggle desktop lyrics, the mini player, a global shortcut and the menu bar item, and check the desktop widget follows a song change.
- [ ] **Step 9:** Commit: `refactor: one table for what each system offers`.

### Task 3: Images, colours, clipboard and haptics on both systems

**Files:**
- Create, in `Sources/KresUI/Shared/Platform/`: `PlatformImage.swift`, `ImageFile.swift`, `Clipboard.swift`, `Haptics.swift`; `Tests/KresUITests/PlatformTests.swift`
- Modify: `ImageCache`, `ArtworkImage`, `TrackRowView`, `ArtworkPalette`, `CardExport`, `LyricCard`, `LyricShareSheet`, `ReplayShareSheet`, `TrackInfoSheet`, `SettingsPages`, `YouTubeLoginSheet`, `Mac/WidgetPublisher`

**Interfaces:**

```swift
typealias PlatformImage // NSImage or UIImage
typealias PlatformFont  // NSFont or UIFont
extension PlatformImage {
    static func from(_ pixels: CGImage) -> PlatformImage
    var pixels: CGImage? { get }
    static var appIcon: PlatformImage { get }
}
extension Image { init(platformImage: PlatformImage) }

enum ImageFile { // ImageIO, one version for both systems
    static func png(_ pixels: CGImage) -> Data?
    static func jpeg(_ pixels: CGImage, quality: Double) -> Data?
}
enum Clipboard {
    @MainActor static func copy(_ text: String)
    @MainActor static func copy(_ pixels: CGImage)
    @MainActor static var text: String? { get }
}
```

`RushHaptics` keeps its three functions and moves to `Haptics.swift`. On iPhone, `alignment` is a selection tick, `levelChange` a light tap and `generic` a medium tap.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func picturesKeepTheirSizeWhenSaved() throws {
    let pixels = try #require(Self.solid(width: 64, height: 36)) // a CGContext filled with one colour
    for data in [ImageFile.png(pixels), ImageFile.jpeg(pixels, quality: 0.85)] {
        let source = try #require(CGImageSourceCreateWithData(try #require(data) as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(image.width == 64 && image.height == 36)
    }
    #expect(PlatformImage.from(pixels).pixels?.width == 64)
}
@Test func buttonTextStaysReadable() {
    func text(on color: Color) -> Color { ArtworkPalette(accent: color, secondaryAccent: color, meshColors: []).onAccent }
    #expect(text(on: Color(red: 1, green: 0.95, blue: 0.6)) == .black.opacity(0.86)) // pale yellow
    #expect(text(on: RushTheme.playingAccent) == .white)
    #expect(text(on: .black) == .white)
}
```

- [ ] **Step 2:** Run `swift test --filter KresUITests`. Expected: does not compile, `ImageFile` is missing.
- [ ] **Step 3:** Implement the wrappers. `onAccent` uses `accent.resolve(in: EnvironmentValues())` and its linear red, green and blue. This gave the same answer as today's version for 1,331 colours spread over the whole range.
- [ ] **Step 4:** Replace every `NSImage`, `NSFont`, `NSPasteboard`, `NSBitmapImageRep` and `NSHapticFeedbackManager` outside `Mac/`. The release page in Settings opens through SwiftUI's `openURL`.
- [ ] **Step 5:** Run `swift test`. Expected: all pass. Then `grep -rnE 'NS(Image|Font|Pasteboard|BitmapImageRep|HapticFeedbackManager)' Sources/KresUI/Shared Sources/KresUI/State`. Expected: only lines in `Shared/Platform`.
- [ ] **Step 6:** By hand on the Mac: copy a song title, copy a lyric card into another app, save one as PNG, and paste a cookie in the sign-in sheet.
- [ ] **Step 7:** Commit: `refactor: share image, clipboard and haptic code between systems`.

### Task 4: Gestures, windows and web pages on both systems

**Files:**
- Create: `Shared/Platform/SystemViews.swift`; `Mac/MacGestures.swift`, `Mac/MacWindowViews.swift`; `Mobile/MobileGestures.swift`, `Mobile/MobileWindowViews.swift`
- Modify: `GesturePrimitives`, `TranslucentWindowBackdrop`, `RootSplitView`, `KaraokeView`, `AirPlayRoutePickerView`, `FloatingGlassPlayerBar`, `ImmersiveNowPlayingView`, `YouTubeLoginSheet`, `SettingsView`, `SettingsPages`, `RustLibraryViews`, `AudioLabsSheet`, `CardExport`, `LyricShareSheet`, `Package.swift`

**Interfaces.** Each of these exists once in `Mac/` and once in `Mobile/`, with the same signature, so shared screens need no `#if`:

| Name | Mac | iPhone in stage 1 |
| --- | --- | --- |
| `trackpadSwipeSkip`, `scrollWheelVolume`, `spacebarPlayPause`, `trackpadSwipeNavigate` | As today | Returns the view unchanged. Finger versions come in stage 2 |
| `func trackpadSwipe(offset: Binding<CGFloat>, isEnabled: Bool, onEnd: @escaping () -> Void) -> some View` | The trackpad part of `RushSwipeActionRow` | Unchanged view. The row's finger drag already works |
| `func mainWindowChrome(isHidden: Bool, toggleSidebar: @escaping () -> Void) -> some View` | The toolbar code now in `RootSplitView` | Unchanged view |
| `func appSettingsAccess() -> some View`, with `\.showAppSettings: () -> Void` in the environment | Opens the Settings window | Shows `SettingsView` as a sheet |
| `func fillsScreenWhileShown() -> some View` | Karaoke's full-screen window code | Unchanged view |
| `func arrowKeyMoves(_ move: @escaping (Int) -> Void) -> some View` | `onMoveCommand`, giving -1 or 1 | Unchanged view |
| `enum AppWindow { @MainActor static func show() }` | `MainWindow.show()` | Does nothing |
| `struct WindowBackdrop: View { let isTranslucent: Bool }` | The window blur | Solid `RushTheme.baseBackground` |

`AirPlayRoutePickerView` takes `activeTint: Color` and `buttonTint: Color` instead of `NSColor`. The sign-in web view keeps its one `Coordinator`; only the wrapper around it differs.

- [ ] **Step 1:** Move the Mac versions out of the shared files without changing them, and point the shared screens at the names above. Run `swift build` and `swift test`. Expected: both pass.
- [ ] **Step 2:** Asking for a file or folder stays on the Mac: Save Image, Save Clip, the custom sound file in Audio Labs and Add Folder. The phone keeps Copy and Share. These four buttons are hidden with `AppPlatform.current == .mac`.
- [ ] **Step 3:** Add the `Mobile/` versions. On a phone, `TranslucentWindowBackdrop` always takes its existing solid branch.
- [ ] **Step 4:** Build for iPhone: `xcodebuild -scheme KresUI -destination 'generic/platform=iOS' -derivedDataPath build/ios CODE_SIGNING_ALLOWED=NO build`. Expected: `BUILD SUCCEEDED`. Fixing the 200 known errors may show more. Each is fixed by moving code into a wrapper, not by changing how the Mac works.
- [ ] **Step 5:** By hand on the Mac, compare with `build/Before.app`: two-finger swipe to skip and to go back, scroll to change volume, space to pause (and not while typing), swipe on a song row, double-click the title bar, the see-through window, karaoke entering and leaving full screen, AirPlay, arrow keys in Settings, Settings opening from both gear buttons, and signing in.
- [ ] **Step 6:** Commit: `refactor: separate Mac windows and gestures from shared screens`.

### Task 5: The iPhone and iPad app

**Files:**
- Create: `Apps/iOS/project.yml`, `Apps/iOS/App/KresMobileApp.swift`, `Apps/iOS/App/Assets.xcassets`, `Scripts/build-ios.sh`, `Sources/KresUI/Mobile/MobileRoot.swift`
- Modify: `.gitignore`, `CONTRIBUTING.md`, `docs/ARCHITECTURE.md`

**Interfaces:**
- Consumes: the `KresUI` product.
- Produces: `public struct MobileRoot: View` with `public init()`. It shows `RootSplitView` with the same environment values as `RushApp`, dark mode, and `appSettingsAccess()`.

- [ ] **Step 1:** `project.yml` describes one app, `KresMusic`: iOS 26.0, `com.kresmusic.player`, iPhone and iPad, package path `../..`, product `KresUI`, background mode `audio`, a launch screen, `NSLocalNetworkUsageDescription` left out, and all three `Resources/*.xcstrings` files as resources. iPad allows every orientation. The version and build number are read from `assemble-app.sh`, so there is still only one place to change them.
- [ ] **Step 2:** `KresMobileApp` is `@main`, calls `SessionPrivacy.purgeSavedCopies()` first, and shows `MobileRoot()` in a `WindowGroup`. The asset catalog holds `Resources/AppIcon.png` as the app icon and again as a plain picture named `Logo`, which `PlatformImage.appIcon` loads on iPhone.
- [ ] **Step 3:** `Scripts/build-ios.sh` runs `build-rust.sh --ios` if the iPhone parts of `build/KresCoreFFI.xcframework` are missing, then `xcodegen generate`, then `xcodebuild` without signing. The generated `Apps/iOS/*.xcodeproj` and `Info.plist` are git-ignored.
- [ ] **Step 4:** Run `./Scripts/build-ios.sh`. Expected: `BUILD SUCCEEDED`, and the app holds `Localizable.strings` for 23 languages.
- [ ] **Step 5:** Commit: `feat: an iPhone and iPad app around the shared screens`.

### Task 6: It opens to Home

**Files:** Modify whatever the checks below show, and `.github/workflows/ci.yml`.

- [ ] **Step 1:** Start the app in a simulator that has never had it, signed out, on an iPhone and on an iPad Pro 13-inch. Expected: Home fills with songs. The iPad shows the full Mac layout. The iPhone shows the Mac's narrow layout with the icon sidebar, which looks cramped: that is expected until stage 2.
- [ ] **Step 2:** Play a song in the simulator. Expected: sound, a moving progress bar and lyrics. Open Settings, and check the pages match the list in Task 2.
- [ ] **Step 3:** Turn the Mac's network off, delete the app from the simulator, install it again and open it. Expected: Home shows its message and Try Again, and the app stays open. Turn the network back on.
- [ ] **Step 4:** Check that nothing listens on port 26369 while the iPhone app runs: `lsof -nP -iTCP:26369 -sTCP:LISTEN`, with the Mac app quit. Expected: no output.
- [ ] **Step 5:** CI gets a second job, `ios`, that runs beside the Mac job: the Rust targets `aarch64-apple-ios` and `aarch64-apple-ios-sim`, XcodeGen from Homebrew, then `./Scripts/build-ios.sh`.
- [ ] **Step 6:** Final check of everything, run side by side: `swift test`, `(cd rust && cargo test --workspace && cargo clippy --workspace)`, and `swiftlint`. Then `./Scripts/bundle-app.sh`, `check-intents.sh` and `build-ios.sh`.
- [ ] **Step 7:** Commit: `ci: build the iPhone app on every change`.

## Not in this stage

Touch gestures come first in stage 2: the user wants the iPad to be the MacBook app plus touch gestures (2026-12-23).

The iPhone app from this stage is for development only and is not released. Stage 2 has to add the protection for saved sign-ins (locked until first unlock, kept out of backups), background play checks, calls and headphones, the phone arrangement, flexible sheet sizes, touch gestures, the widget and Siri on iPhone.
It also has to reword the text that says "this Mac" (Listening History, Replay) or "Quit and reopen" (Language), in all
23 languages.
