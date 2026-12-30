# KresMusic architecture

KresMusic is a Swift app with a Rust workspace for local data and a few services. This page describes what the code does today.

## Layout

| Path | Contents |
| --- | --- |
| `Sources/Rush` | Starts the Mac app, nothing else |
| `Sources/KresUI/State` | App state and the link to the Rust core |
| `Sources/KresUI/Shared` | SwiftUI screens, player, settings and theme |
| `Sources/KresUI/Mac` | What only a Mac has: menus, mini player, desktop lyrics, the lock screen, global shortcuts, widget updates |
| `Sources/RushCore` | YouTube Music client, sign-in, playback engine, DSP, lyrics, Web Remote, Discord, scrobbling |
| `Sources/RushCore/Party` | Party guests, their turns and whose song is whose |
| `Sources/KresWidget` | The desktop widget, a program of its own inside the app |
| `Sources/KresShared` | What the app and the widget both need |
| `Sources/KresCoreBindings` | Generated UniFFI bindings (do not edit) |
| `rust/crates` | The Rust workspace |
| `WebRemote` | The page served to the Web Remote |
| `Tests/RushTests` | Swift tests |

The iPhone and iPad app is no longer developed. It is kept on the [`archive/ios`](https://github.com/PhxpL/Kres-Music/tree/archive/ios) branch, and `ARCHIVE.md` there says how to bring it back.

## Rust crates

| Crate | Purpose |
| --- | --- |
| `kres-ffi` | The interface Swift calls; builds `KresCoreFFI.xcframework` |
| `kres-domain` | Shared models and traits |
| `kres-net` | HTTP client with HTTP and SOCKS5 proxy support |
| `kres-store` | SQLite storage and migrations |
| `kres-library` | Downloads and local folder indexing |
| `kres-stats` | Play history and Replay summaries |
| `kres-audio` | Sleep timer and audio processing building blocks |
| `kres-lyrics` | Lyrics providers, parsing and translation |
| `kres-canvas` | Animated album art lookup |
| `kres-innertube` | YouTube Music requests |
| `kres-integrations` | ListenBrainz scrobbling client (`ListenBrainzClient`); Discord, Last.fm, and remote control live in Swift `Sources/RushCore/Integrations/` |

Some crates hold more than the app calls. Playback, YouTube Music browsing, lyrics fetching, Discord and the Web Remote still run in Swift on macOS 26. The Rust crates (`kres-innertube`, `kres-lyrics`, `kres-canvas`, `kres-integrations`, `kres-store`, `kres-library`, `kres-stats`, `kres-net`, `kres-audio`, `kres-domain`) are intentionally kept intact as the portable logic/API core for a future separate Windows app.

## Where the app uses Rust

`Sources/KresUI/State/RustCoreBridge.swift` is the only place the app talks to Rust. It covers proxy settings and testing, downloads, local folders, Replay, the sleep timer, lyrics translation and album canvas.

## Data

- SQLite database in `~/Library/Application Support/KresMusic/`
- Credentials are files readable only by your user (`0600`) under that folder, written by `KeychainStore`; despite the name, they are not in the macOS Keychain

## Build

`Scripts/build-rust.sh` compiles `kres-ffi`, generates the Swift bindings and packages the xcframework. `Scripts/bundle-app.sh` runs it, builds the app, and calls `Scripts/assemble-app.sh`, which holds the version number, adds the languages, the widget and the Siri actions, and signs the result. `Scripts/build-dmg.sh` makes the disk image.
