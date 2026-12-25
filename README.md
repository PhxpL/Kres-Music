<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/images/hero-still.webp">
    <img src="docs/images/hero.webp" width="100%" alt="KresMusic, a native Mac player for YouTube Music. Lyrics light up word by word under a drop of glass.">
  </picture>
</p>

<p align="center">
  <b>YouTube Music as a real Mac app, with lyrics that light up word by word.</b><br>
  Free and open source. No web page in a window: it is SwiftUI on the outside and Rust underneath.
</p>

<p align="center">
  <a href="https://github.com/PhxpL/KresMusic/releases/latest/download/KresMusic.dmg"><b>Download for macOS</b></a>
  &nbsp;&nbsp;&nbsp;
  <a href="https://github.com/PhxpL/KresMusic/releases/latest">What's new</a>
  &nbsp;&nbsp;&nbsp;
  <a href="https://github.com/PhxpL/KresMusic/releases/download/v1.0.3/KresMusic-promo.mp4">Watch the video</a>
  &nbsp;&nbsp;&nbsp;
  <a href="https://github.com/PhxpL/KresMusic/issues/new/choose">Report a bug</a>
</p>

<p align="center"><sub>Needs macOS 26 or later on a Mac with Apple silicon.</sub></p>

> [!IMPORTANT]
> **KresMusic is a beta.** Expect rough edges, and please report what breaks. It is an unofficial app: it is not made by, affiliated with, or endorsed by Google or YouTube, and a change on YouTube's side can stop parts of it from working. Read [Before you install](#before-you-install) first.

## Lyrics are the main event

![The full-screen player, with the cover on the left and lyrics lighting up word by word on the right](docs/images/lyrics.webp)

Lyrics light up word by word when a timed version exists, and line by line when it doesn't. Click a line to jump to it, translate the song, or float the current line over your other windows. The whole window takes its colours from the cover.

<table>
  <tr>
    <td width="50%"><img src="docs/images/karaoke.webp" alt="Karaoke view with very large lyrics and a Quieter Vocals switch"></td>
    <td width="50%"><img src="docs/images/lyric-cards.webp" alt="Share Lyrics window with a story-sized card preview"></td>
  </tr>
  <tr>
    <td valign="top"><b>Karaoke</b><br>Big lyrics, quieter vocals, and nothing else on screen.</td>
    <td valign="top"><b>Lyric cards and clips</b><br>Pick up to four lines and save them as an image or a short moving clip.</td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/images/import.webp" alt="Import window that has found all twelve songs of a Spotify playlist"></td>
    <td width="50%"><img src="docs/images/phone.webp" alt="The remote on a phone, showing the cover, playback buttons and volume"></td>
  </tr>
  <tr>
    <td valign="top"><b>Bring your playlists</b><br>Paste an Apple Music or Spotify link. KresMusic finds each song and saves a private YouTube Music playlist.</td>
    <td valign="top"><b>Your phone is the remote</b><br>Scan a code, and control the music from the sofa. Nothing to install on the phone.</td>
  </tr>
</table>

## Made for the Mac

![The Home page, with quick picks and albums tinted by the song that is playing](docs/images/home.webp)

**Playback.** A queue that is still there after you quit, gapless playback, crossfade up to 12 seconds, even volume between songs, AirPlay, and a sleep timer.

**Sound.** A 10-band equalizer, bass boost, spatial presets, and playback from 0.5× to 2×.

**Party Mode.** Guests scan a code and add songs to your queue from their phones, taking turns. They can't skip, pause or change the volume. Start one from the Playback menu or the queue.

**Around the system.** A mini player, menu bar controls, global shortcuts, Siri and Shortcuts actions, and a widget for the desktop.

**Your library.** Home that keeps going as you scroll, playlists, liked music, multiple accounts and brand channels, and Replay, a picture of your listening you can share.

**Look.** Liquid Glass controls, colours taken from the cover, and switches for less motion and less transparency.

**Connections.** Last.fm and ListenBrainz, each off until you turn it on. Discord also works, with your own Discord Application ID. HTTP and SOCKS5 proxies work for the whole app.

**22 languages besides English.** Arabic, Chinese (Simplified and Traditional), Czech, Dutch, French, German, Hindi, Indonesian, Italian, Japanese, Korean, Malay, Polish, Portuguese (Brazil), Russian, Spanish, Swedish, Thai, Turkish, Ukrainian and Vietnamese. Corrections from native speakers are very welcome.

## Before you install

**Do I need an account?** You can search and play without signing in. Your library, likes and playlists need a Google account.

**Is it allowed by YouTube?** KresMusic is unofficial, and Google has not approved it. [YouTube's terms](https://www.youtube.com/t/terms) limit how its service may be used, and let Google suspend accounts that break them. Decide for yourself whether to sign in with your main account.

**Why does macOS warn me?** The app is not notarized by Apple yet. The code is all here, so you can read it or [build it yourself](#build-it-yourself).

**Will it run on my Mac?** Only with macOS 26 or later and Apple silicon. There is no Intel, Windows or Linux version.

## Install

1. [Download KresMusic.dmg](https://github.com/PhxpL/KresMusic/releases/latest/download/KresMusic.dmg) and open it.
2. Drag **KresMusic** into **Applications**.
3. Open it. macOS will stop the first launch, because the app is not notarized by Apple.
4. Go to **System Settings › Privacy & Security**, scroll down, and click **Open Anyway**. You do this once.

If you prefer the Terminal, this does the same as step 4:

```bash
xattr -dr com.apple.quarantine /Applications/KresMusic.app
```

Only do this for apps you trust. You can also [build KresMusic yourself](#build-it-yourself).

## Shortcuts

| Keys | Action |
| --- | --- |
| <kbd>Space</kbd> | Play or pause |
| <kbd>⌘</kbd> <kbd>→</kbd> / <kbd>⌘</kbd> <kbd>←</kbd> | Next or previous song |
| <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>→</kbd> / <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>←</kbd> | Skip 10 seconds |
| <kbd>⌘</kbd> <kbd>↑</kbd> / <kbd>⌘</kbd> <kbd>↓</kbd> | Volume |
| <kbd>⌘</kbd> <kbd>F</kbd> | Search |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>F</kbd> | Full-screen player |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>K</kbd> | Karaoke |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>D</kbd> | Desktop lyrics |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>M</kbd> | Mini player |
| <kbd>⌘</kbd> <kbd>E</kbd> | Audio Labs |

Global shortcuts, which work while you are in other apps, are set in **Settings**.

## Privacy

KresMusic has no servers, no analytics and no ads.

- **Sign-in** happens on Google's own page. The session stays on your Mac, in a file only your user account can read, and signing out deletes it.
- **Listening history** for Replay stays on your Mac. You can clear it at any time.
- **Your queue** is kept on your Mac, so the next launch goes on where you stopped. Nothing is saved during a Private Session.
- **Lyrics sites** get the title, artist, album and length of a song, or its YouTube ID, to find its lyrics. To stop that, turn on both **Private Session** and **Strict Private Session** in **Settings › Privacy**.
- **Translating lyrics** sends the text of the lyrics to Google Translate.
- **Importing a playlist** opens the link you paste on Apple's or Spotify's site.
- **Apple** gets the title and artist of a song to find its moving cover, while the full-screen player is open. A switch in Settings turns that off.
- **A volunteer-run list** of moving covers (`vivimusicanvas.mkmdevilmi.workers.dev`) is downloaded when Apple has none. No song is named to it, but its server sees your network address. The same switch turns it off.
- **The phone remote** is off by default. When it is on, only phones you pair can connect.
- **Party guests** can search and add songs only while a party is running. The app forgets them, and the code, when it ends.
- **Update checks** ask GitHub once a day and send nothing about you. Nothing installs by itself.

Found a security problem? Please follow [SECURITY.md](SECURITY.md) instead of opening an issue.

## Known limitations

- Songs can't be downloaded for offline listening.
- Quieter Vocals turns down whatever sits in the middle of a mix. On some songs that is more than the voice.

## Build it yourself

You need macOS 26, Xcode 26 and [Rust](https://rustup.rs) with the `aarch64-apple-darwin` target.

```bash
git clone https://github.com/PhxpL/KresMusic.git
cd KresMusic
./Scripts/bundle-app.sh
open build/KresMusic.app
```

[CONTRIBUTING.md](CONTRIBUTING.md) explains how to run the tests and send a change. [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) shows how the Swift and Rust halves fit together.

## License and credits

KresMusic is released under the [MIT License](LICENSE). Some interface code is adapted from other open-source projects; their licenses are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

Lyrics are provided by [BetterLyrics](https://github.com/better-lyrics/better-lyrics), [lrc.red](https://lrc.red), [SimpMusic](https://www.simpmusic.org) and [LRCLIB](https://lrclib.net).

YouTube and YouTube Music are trademarks of Google LLC. Apple Music is a trademark of Apple Inc. Spotify is a trademark of Spotify AB. The songs, covers and lyrics in the pictures on this page were made up.
