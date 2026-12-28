# KresMusic guide

[Install](#install) · [Everything it can do](#everything-it-can-do) · [Keyboard shortcuts](#keyboard-shortcuts) · [What doesn't work yet](#what-doesnt-work-yet)

## Install

1. [Download KresMusic.dmg](https://github.com/PhxpL/Kres-Music/releases/latest/download/KresMusic.dmg) and open it.
2. Drag **KresMusic** into **Applications**, then open it.
3. macOS stops the first launch, because Apple has not checked the app. Go to **System Settings › Privacy & Security**, scroll down, and click **Open Anyway**. You do this once.

If you prefer the Terminal, this does the same as step 3:

```bash
xattr -dr com.apple.quarantine /Applications/KresMusic.app
```

Only do this for apps you trust. The code is all here, so you can also read it or [build it yourself](../CONTRIBUTING.md).

## Everything it can do

**Lyrics.** They light up word by word when a timed version exists, and line by line when it doesn't. Click a line to jump to it, show how a Japanese, Korean or Chinese song is pronounced and what it means, float the current line over your other windows, or place lyrics directly on your desktop wallpaper behind your desktop icons.

**Around your Mac.** A MacBook Notch / Dynamic Island player (`⌃⌥N`) with word-synced lyrics and song-colored equalizer, Global Quick Search (`⌃⌥F`) over any full-screen app, ShazamKit Song Recognition (`⌃⌥⇧F`), mini player, menu bar controls, Siri and Shortcuts, and a desktop widget.

**Playing music.** No gaps between songs, crossfade up to 12 seconds, even volume, AirPlay and a sleep timer. A song that won't play is skipped, and your queue is still there after you quit.

**Sound.** A 10-band equalizer, bass boost, spatial sound, and playback from 0.5× to 2×.

**Party Mode.** Friends scan a code and add songs to your queue from their phones, taking turns. They can't skip, pause or change the volume. Start one from the Playback menu or the queue.

**Around your Mac.** A mini player, menu bar controls, shortcuts that work in any app, Siri and Shortcuts, and a desktop widget.

**Your lock screen.** Fill the locked screen with the cover of your song, moving when the album has a moving one. Turn it on in **Settings › Lock Screen**. Any key brings back the password field.

**Your library.** Playlists, liked music, several accounts and brand channels, songs from your own files, Subsonic / Navidrome media servers (Beta), and Replay, a picture of your listening that you can share.

**Look.** Colors taken from the cover, and switches for less motion and less transparency.

**Connections.** Last.fm and ListenBrainz, each off until you turn it on. Discord Rich Presence works out of the box for free (no setup ID required). The whole app can use an HTTP or SOCKS5 proxy.

**Languages.** English and 22 more: Arabic, Chinese (Simplified and Traditional), Czech, Dutch, French, German, Hindi, Indonesian, Italian, Japanese, Korean, Malay, Polish, Portuguese (Brazil), Russian, Spanish, Swedish, Thai, Turkish, Ukrainian and Vietnamese. Corrections from native speakers are very welcome.

## Keyboard shortcuts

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
| <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>F</kbd> | Global Quick Search (over any app) |
| <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>N</kbd> | Toggle Notch Player |
| <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>F</kbd> | Recognize Song (ShazamKit) |
| <kbd>⌘</kbd> <kbd>E</kbd> | Audio Labs |

Global shortcuts, which work while you are in other apps, are set in **Settings**.

## What doesn't work yet

- Songs can't be saved for offline listening.
- Quieter Vocals turns down whatever sits in the middle of a mix. On some songs that is more than the voice.
- Check open issues or report a bug on [GitHub Issues](https://github.com/PhxpL/Kres-Music/issues).
