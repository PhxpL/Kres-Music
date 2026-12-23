# KresMusic on iPhone, iPad and Android: system design

Date: 2026-12-23. Status: approved by the user on 2026-12-23. Nothing has been built yet.

Items marked **(my call)** were not discussed. They fill gaps found while reading the code, and any
of them can be changed.

## Why

KresMusic is a Mac app today. The user wants the same app on iPhone, iPad and Android: the same
design, built from the code that already exists, not a fresh start.

## Goals

- Someone who knows the Mac app recognises every screen on their phone or tablet.
- The Mac code is the base. A fix to shared code reaches every app.
- Music keeps playing when the screen is locked, with controls on the lock screen.
- The Mac app keeps working the same at every step.

## Not included

- A server, analytics or ads. KresMusic has none, and that stays true.
- The App Store and Google Play. KresMusic asks YouTube for songs by presenting itself as YouTube's
  own apps, so both stores are expected to reject it.
- A redesign for phones, or moving the Swift logic into Rust.

It has failed if the phone apps look like different products, or if YouTube fixes have to be written
twice.

## What the user decided

- Same design as the Mac on every device, reusing the base code.
- Android option A: the existing Swift logic, with Android screens copied from the Mac design.

Distribution through GitHub, like the Mac app, is an assumption the user has not confirmed.

## Approaches for Android

1. **Swift logic compiled for Android, screens and audio in Kotlin (chosen).** One copy of the
   YouTube, sign-in, lyrics and import code. The trade-off is a second set of screens to keep
   matched, and a bridge between Swift and Kotlin.
2. **Skip, which runs SwiftUI on Android.** More screens reused, but its documentation does not list
   the glass, the moving colour background or the cover animation, which are the look of this app.
3. **Move the logic to Rust and share that.** Rejected: it rewrites code that already works.

## What was checked

| Finding | How sure |
| --- | --- |
| All of `RushCore` compiles for iPhone | Compile check passed. Never run on a device |
| The Mac screens give 200 errors for iPhone, in 27 of 43 files, mostly Mac windows, mouse and image code | Compile check on a copy. Fixing these may reveal more |
| The Mac screens already have narrow layouts: the player bar changes below 780 and 430 points, and the full-screen player stacks below 740 | Read in the code |
| Swift has an official Android SDK, starting with Swift 6.3 | Swift.org |
| Swift networking and `@Observable` work on Android | **Not confirmed.** Tested in stage 3 |

## System structure

```
     Mac                iPhone + iPad              Android
 +-----------+         +--------------+      +------------------+
 | Mac parts |         | Mobile parts |      | Kotlin screens   |
 | windows,  |         | touch, phone |      | Compose, Media3  |
 | menu bar  |         | arrangement  |      | audio, widget    |
 +-----+-----+         +------+-------+      +--------+---------+
       |                      |                       |
 +-----+----------------------+-------+      +--------+---------+
 | KresUI: shared SwiftUI screens     |      | Android bridge   |
 +-----------------+------------------+      +--------+---------+
                   |                                  |
 +-----------------+----------------------------------+---------+
 | KresState: what is on screen, queue, account, search, lyrics |
 +-----------------+--------------------------------------------+
 | RushCore: YouTube Music, sign-in, import, lyrics, sound maths|
 +-----------------+--------------------------------------------+
 | Rust core: database, Replay, translation, canvas, proxy test |
 +--------------------------------------------------------------+
          |                    |                  |
    YouTube Music         Lyrics sites      Apple Music / Spotify links
```

### Project layout

Everything stays in this repository.

| Path | Contents | New? |
| --- | --- | --- |
| `Sources/RushCore` | As today. Apple-only files are grouped so Android can skip them | Existing |
| `Sources/KresState` | `AppState`, `RustCoreBridge`, `RemotePage`, moved from `Sources/Rush/State` | Moved |
| `Sources/KresUI/Shared` | Theme, player, lyrics, Home, Search, Library, settings, sharing | Moved |
| `Sources/KresUI/Mac` | Mini player, desktop lyrics, menu bar, global shortcuts, window code | Moved |
| `Sources/KresUI/Mobile` | Slide-in sidebar, touch gestures, iPhone image and share code | New |
| `Sources/Rush` | Only the few lines that start the Mac app | Shrinks |
| `Sources/KresShared`, `Sources/KresWidget` | Widget, adapted for iPhone and iPad | Existing |
| `Sources/KresAndroidBridge` | The only Swift code Kotlin may call | New |
| `Apps/iOS` | Xcode project: icon, permissions, languages, widget. No screens | New |
| `Apps/Android` | Gradle project: Kotlin screens, audio service, widget | New |
| `Design/tokens.json` | Colours, sizes, spacing and animation timings | New |
| `rust/` | As today, also built for Android | Existing |

Files move with their history. Moving is separate from changing: a move lands first, with the Mac app
building and passing its tests, before any behaviour changes.

`KresState` is split out in stage 3, when Android first needs it. Until then those files sit in
`KresUI`, so the iPhone app does not wait for it.

### What each part may know

- `RushCore` knows nothing about screens.
- `KresState` does not import SwiftUI or AppKit once it is split. Colours become plain numbers there
  and turn into `Color` in `KresUI`. Desktop lyrics, the mini player, the widget, notifications,
  image loading and Discord are reached through small protocols that each app fills in or leaves out.
- `RustCoreBridge` stays the only place the app talks to Rust, on Android too. Android links the same
  Rust library, so no second set of Rust bindings is needed **(my call)**.

## Same design on every screen

The Mac app is the reference. When a screen differs from it, that is a bug unless it is listed here.

### Which arrangement is used

| Device | Arrangement |
| --- | --- |
| iPhone (always upright) | Phone |
| iPad, upright, sideways or in a window | Phone, wider |
| Mac | Mac. Under 780 points wide, with the icon-only sidebar |

Changed on 2026-12-23: the user first decided that the iPad is the Mac app with touch, and then that its
layout is the same as the iPhone's, only wider.

### Phone arrangement

```
 Home                          Sidebar open               Full-screen player
 +----------------------+      +----------------+-----+   +----------------------+
 | [=]  Home        (o) |      | Discover       |     |   | [v]   Lyrics | Queue |
 | Quick picks          |      |  Home          |     |   |      [ cover ]       |
 | [] Low Tide          |      |  Explore       |     |   | Paper Lanterns   (h) |
 | [] Kite Weather      |      |  Search        |     |   | ----o--------------- |
 | Albums for you       |      | Library        |     |   |    <<  ( || )  >>    |
 | [    ] [    ] [   ]  |      |  Library       |     |   |                      |
 |                      |      |  Liked Music   |     |   | Leave the lights low,|
 | ([] Paper..  || >> ) |      | Playlists      |     |   | stay a while         |
 +----------------------+      +----------------+-----+   +----------------------+
```

- **Sidebar:** the same sidebar with the same order, sliding in from the left. Swiping right from the
  left edge opens it on a top-level page. On inner pages that swipe goes back. A three-line icon at the
  top of the sidebar opens and closes it, in place of the Mac's sidebar, Back and Forward buttons, and the
  open sidebar has the same song colours as the page (asked for by the user on 2026-12-23).
- **Player bar:** the same glass bar, at the bottom. While the page scrolls it becomes the pill, which goes
  into the sidebar under the icons (drawn by the user on 2026-12-23). Tapping the cover opens the
  full-screen player, and swiping down closes that. The keyboard covers the bar, and scrolling puts the
  keyboard away.
- **Fade:** pages fade out behind the bar, on the Mac, iPad and iPhone (asked for by the user on 2026-12-23).
- **Lyrics and queue:** a small box at the bottom right, above the player. It grows out of the icon you tap and
  shrinks back into it. They are inside the full-screen player too.
- **Phone held sideways:** the app stays upright (decided by the user on 2026-12-23). The iPad still turns.
- **Sheets:** Audio Labs, import, sharing and song info fill the width. Import is a fixed
  520-point square today, so it needs a flexible size.

### iPad

Decided by the user on 2026-12-23: the iPad has the iPhone's layout, only wider. The three-line icon, the
sidebar that slides over the page in the song's colours, the player at the bottom and its pill in the
sidebar are all the same. Lyrics and queue open beside the page, because there is room. In an iPad window
the three-line icon moves below the window's own buttons. Unlike the iPhone, the iPad turns sideways.

### Mouse and keyboard

| On the Mac | On a touch screen |
| --- | --- |
| Hover to show a play button | Button always visible, or tap the row |
| Right-click menu | Long press, plus the existing `...` button |
| Trackpad swipe on the player to skip | Finger swipe on the player |
| Trackpad swipe to go back | Finger swipe from the left edge |
| Trackpad swipe on a song row | Finger swipe on the row |
| Keyboard shortcuts | Kept on iPad with a keyboard, the same keys |

Buttons get a touch area of at least 44 points (48 on Android), even where the drawing stays smaller.

### Keeping the apps matched

- `Design/tokens.json` holds the numbers in `RushTheme.swift` and `RustGlassEngine.swift` today. A script
  generates the Swift and Kotlin versions, and the automatic checks fail if they are out of date.
- The 22 translations stay in `Resources/*.xcstrings`. A script generates Android's language files.
- Screens are compared with the Mac at the same width, using the made-up songs from the README pictures.

### Where Android cannot be identical

- **Glass:** Apple's effect does not exist there. Android 13 and later draws a close copy with a
  graphics shader. Android 12 shows a blurred, tinted panel. Reduce Transparency uses the solid look.
- **Icons:** Apple's symbols may only be used on Apple devices. Android uses an open icon set, chosen
  symbol by symbol to match.
- **Font:** Apple's font is also Apple-only. Android uses Inter, which is similar and free to include
  **(my call)**.

## Features on each device

| Feature | Mac | iPhone, iPad | Android |
| --- | --- | --- | --- |
| Home, Explore, Search, Library, Liked Music, playlists, artists | Yes | Yes | Yes |
| Sign-in, several accounts, brand channels | Yes | Yes | Yes |
| Queue, shuffle, repeat, autoplay | Yes | Yes | Yes |
| Gapless, crossfade, even volume, speed, sleep timer | Yes | Yes | Yes |
| Equalizer, bass boost, spatial presets, Quieter Vocals | Yes | Yes | Yes |
| Word-by-word lyrics, translation, karaoke | Yes | Yes | Yes |
| Lyric cards and clips, Replay, Apple Music and Spotify import | Yes | Yes | Yes |
| Last.fm, ListenBrainz, HTTP and SOCKS5 proxy | Yes | Yes | Yes |
| Song-change notifications | Yes | No, the lock screen shows it | No, the player notification shows it |
| Home-screen widget | Yes | Yes | Yes |
| Voice and shortcuts | Siri | Siri | Media buttons and Assistant play controls only |
| Play to other speakers | AirPlay | AirPlay | The system's own output picker |
| Desktop lyrics, mini player window, menu bar, global shortcuts, Discord | Yes | No | No |
| Phone remote | Yes | No | No |
| Party Mode | Yes | Yes | Later |
| Downloads page | Yes | No | No |
| Local Library page | Yes | No | No |

The last two are left out **(my call)**. On the Mac, no button starts a download, and Local Library
lists files but does not play them. They can be added once they do something.

## iPhone and iPad

- **Version:** iOS and iPadOS 26, which the project already targets.
- **Screens:** the shared SwiftUI screens. Mac image, clipboard, haptic and web-view code goes behind
  one small file per job, with a Mac and a mobile version.
- **Playback:** the existing `DualDeckAudioEngine`. Four things must be added:
  - Permission to play in the background.
  - Pausing for calls and other apps, and resuming when iOS says to. There is no code for this today.
  - Pausing when headphones are unplugged.
  - Checking that `RangeProxyServer`, the small local server that feeds the player, still answers after
    the phone wakes. If not, it restarts and the song reloads at the same position.
- **Volume:** the slider becomes the system volume. The app's own level stays at full, because an app
  level of 85% would make it quieter than every other app.
- **Lock screen and Control Center:** the existing `NowPlayingBridge` already has an iPhone path.
- **Widget:** the Mac widget reads a folder in the user's home and talks through Mac-only
  notifications. On iPhone it uses a shared App Group folder, and its buttons run the existing
  `AudioPlaybackIntent` actions. Whether App Groups survive installing with a free Apple account must
  be tested. If they don't, the app ships without the widget for those people.

## Android

### Version and devices

Android 12 or later, on 64-bit ARM phones and tablets **(my call)**. A 64-bit Intel build is made for
emulators only. Swift is expected to add around 60 MB, going by Skip's own figure.

### What is Swift and what is Kotlin

| Swift, shared | Kotlin, Android only |
| --- | --- |
| YouTube requests and reading the answers | Every screen, in Jetpack Compose |
| Finding a playable song address | Playing it, with Media3 ExoPlayer |
| Accounts, cookies, signing requests | The page where the user signs in |
| Queue order, shuffle, repeat, autoplay | Two players, crossfade and gapless timing |
| Equalizer settings and filter values | Applying the filters to the sound |
| Lyrics fetching, reading and timing | Drawing the lyrics |
| Import and song matching | Notification, lock screen, widget |
| `AppState` | Reading it and sending taps back |

### Changes to the Swift code

- **Queue:** order, shuffle, repeat and autoplay rules move out of `DualDeckAudioEngine` into a plain
  `PlaybackQueue` type that both engines use. The existing playback tests must pass unchanged.
- **Engine:** Android gets a Swift engine with the same functions and values as `DualDeckAudioEngine`.
  It owns a `PlaybackQueue` and tells the Kotlin players what to load, play and fade. `AppState` uses
  whichever engine belongs to the system, through one type name.
- **Sound:** `AudioDSPSettings`, the presets and the filter calculation move out of the file that uses
  Apple's audio code. `VocalReducer` already uses only Foundation. Kotlin applies the numbers in a
  Media3 audio processor. No Swift call is made per audio buffer.
- **Network:** everything already goes through `ProxiedSession`. Android gets its own version of it.
  Proxy support today uses Apple's Network framework, which Android lacks.
- **Song data:** `RangeProxyServer` is not used. Media3 can request parts of a file and send the needed
  headers itself, with the same part size.
- **Small swaps:** `CryptoKit` becomes Swift Crypto for signing requests, and Apple's logging becomes a
  small wrapper.

### The bridge

`KresAndroidBridge` is deliberately narrow:

- **Kotlin to Swift:** actions such as open page, search, play, seek, like, change a setting.
- **Swift to Kotlin:** a snapshot per area (player, queue, page, search, lyrics, account, settings),
  sent when it changes.
- Snapshots are complete and read-only, so a missed one cannot leave a screen half updated.
- Playback position is not streamed. Kotlin reads its own player's clock, which keeps lyrics smooth.
- Kotlin keeps no copy of the rules. If a screen needs a decision, Swift makes it.
- Errors cross as a kind and a translated message. A Swift error must never close the app.

`AppState` runs on Swift's main thread, which Android does not run by itself. The bridge has to connect
it to Android's main thread. This is one of the first things tested.

### Background play

A Media3 `MediaSessionService` runs while music plays. It provides the notification, lock screen,
headphone buttons, pausing for calls and pausing when headphones are unplugged.

Phones close apps to free memory, which rarely happens on a Mac. On iPhone, iPad and Android the
queue, song and position are saved, and come back paused. The Mac does not do this today **(my call)**.
A private session is not saved.

## Sign-in and private data

Sign-in stays on Google's own page. The app reads the resulting session, as it does on the Mac, and
the paste-a-cookie option stays as the fallback.

| | iPhone, iPad | Android |
| --- | --- | --- |
| Sign-in page | `WKWebView`, using the existing capture code | Android `WebView`, with the same checks |
| Where sessions are kept | The existing private files, inside the app's own storage | The same, in the app's private storage |
| Extra protection | Files locked until the phone is first unlocked after a restart | Private storage is already encrypted and closed to other apps |
| Backups | Sessions excluded | Sessions excluded |

- Sessions are never logged, never put in a snapshot to Kotlin, and never sent anywhere but Google.
  The one exception is the sign-in page itself, where Kotlin reads the cookies once, passes them to
  Swift and clears the page's data.
- Signing out deletes the files.
- Google may refuse sign-in inside an app's web page. It works on the Mac, but has to be tested on both
  phones early.
- Accounts, Replay history and settings do not sync between devices. Playlists and likes do, because
  they live in the YouTube account.

## When things go wrong

| Problem | What happens |
| --- | --- |
| No connection | The page says so with Try Again. The current song continues from what is already loaded |
| A song address has expired | New, for every app **(my call)**: a fresh one is requested once and the song continues at the same position. Today the Mac stops with a message, and the next try gets a fresh address |
| A song cannot be played | Playback stops with a message, as on the Mac |
| Wi-Fi changes to mobile data | The song continues. The next request uses the new connection |
| YouTube changes something | Every app is affected. The fix goes into `RushCore`, then all apps are released |
| The proxy is set but unreachable | Nothing is sent around it, as on the Mac |

Mobile data has its own sound quality setting, High by default and the same as Wi-Fi **(my call)**.

## Installing and updating

| | How | What people should know |
| --- | --- | --- |
| iPhone, iPad | An unsigned `.ipa` on GitHub, which people sign with a tool such as AltStore or SideStore | With a free Apple account the app stops opening after 7 days unless refreshed. A paid account makes that a year |
| Android | A signed `.apk` on GitHub | Google planned limits on unverified developers from September 2026 in Brazil, Indonesia, Singapore and Thailand, and worldwide in 2027 |

- The Android signing key is made once. It must be backed up outside the repository: if it is lost,
  nobody can update without reinstalling.
- The existing daily check for updates is reused and opens the right file. Nothing installs by itself.
- All apps share one version number and one release page.

Google offers a free account limited to 20 devices, and a full one for $25. Which to use, and whether
to verify at all, is the user's decision before the Android release. It does not affect the build.

## Testing

- **Shared code:** the existing Swift tests run on the Mac for every change. New tests cover
  `PlaybackQueue` and the bridge snapshots.
- **iPhone and iPad:** the same tests in the simulator, plus opening each main screen at phone, small
  iPad and large iPad sizes.
- **Android:** Kotlin tests for screens and the audio service, plus a short run on an emulator that
  loads the Swift library, searches with recorded answers and plays a local sound.
- **Real devices:** background play, calls, headphones, sign-in and lock screen controls cannot be
  trusted in a simulator. Each stage ends with a check on a real device.
- Automatic checks for Mac, iPhone and Android run side by side, so one does not wait for another.
- Tests never use a real account or live YouTube.

## Build order

Party Mode is already approved as the next Mac update. It changes the queue code too, so it goes first.

| Stage | Work | Done when |
| --- | --- | --- |
| 1. Make room | Move files into `KresUI`, separate Mac-only code, create `Apps/iOS` | The Mac app behaves the same and passes its tests. The iPhone app opens to Home |
| 2. iPhone and iPad | Phone arrangement, touch, audio additions, widget, `.ipa` | Every "Yes" in the feature table works on a real iPhone, and an iPad has the same layout, wider |
| 3. Android proof | Smallest possible app: search, then play one song through the bridge | It works on a real Android phone, with sign-in tested and the app size known |
| 4. Android logic | Split `KresState`, `PlaybackQueue` and sound settings, then complete the bridge | The Mac and iPhone apps still pass, and Android can reach every shared feature |
| 5. Android app | Screens, sound, background play, widget, `.apk` | Every "Yes" in the feature table works on a real Android phone |

Stage 3 can run early, even beside stage 2, because it decides whether Android option A holds. If Swift
networking fails, requests go through Android's own network library behind `ProxiedSession`. If the
bridge itself fails, work stops and the choice of approach comes back to the user.

Each stage gets its own plan, and each can be released without the next.

## Risks

| Risk | Effect | Plan |
| --- | --- | --- |
| Swift on Android is young, and debugging is limited | Slow or blocked Android work | Stage 3 proves it before any screens are built |
| Google refuses sign-in inside the app | No library or playlists on that phone | Test early. Pasting a cookie remains |
| YouTube blocks the way songs are found | Music stops on every app | One shared fix. It cannot be ruled out |
| Moving files breaks the Mac app | The released app gets worse | Moves land alone, with tests before and after |
| Siri actions depend on a build script that expects the current layout | Siri stops finding them | Check the built app for them in stage 1 |
| Glass and moving colours use too much battery | A warm phone | Pause them when hidden, and in Low Power Mode |

## Left to the builder

The Compose glass shader, the exact icon for each symbol, how snapshots are encoded, the Gradle setup,
and how the shared design file is generated.

## Sources

- [Swift 6.3 release](https://swift.org/blog/swift-6.3-released/)
- [Swift SDK for Android guide](https://www.swift.org/documentation/articles/swift-sdk-for-android-getting-started.html)
- [Swift SDK for Android: current limits](https://www.swift.org/blog/exploring-the-swift-sdk-for-android/)
- [Skip modes and app size](https://skip.dev/docs/modes/), [Skip's supported features](https://skip.dev/docs/modules/skip-ui/)
- [Android developer verification](https://developer.android.com/developer-verification)
- [AltStore FAQ](https://faq.altstore.io/altstore-classic/your-altstore)
