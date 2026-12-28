# Privacy Policy

**Effective date:** December 28, 2026

KresMusic is a **non-commercial, hobby open-source project** made just for fun and shared freely with the community. It has no ads, no analytics, no telemetry, and no tracking servers of its own. Your sign-in, your queue, and your Replay history stay on your Mac.

## 1. Music, Lyrics & Optional Features (On-Device & Third Parties)

KresMusic connects directly from your Mac to external services only when needed to play music, fetch lyrics, or run optional integrations you turn on:

- **YouTube Music** is where the music comes from, so Google can see what you search for and play.
- **Sign-in** happens on Google's own page. The session stays on your Mac, in a file only your user account can read (`0600`), and signing out deletes it.
- **Listening history** for Replay stays on your Mac. You can clear it at any time.
- **Your queue** is kept on your Mac, so the next launch goes on where you stopped. Nothing is saved during a Private Session.
- **Lyrics sites** (`BetterLyrics`, `lrc.red`, `SimpMusic`, `LRCLIB`, and `YouTube Music`) get the title, artist, album, and length of a song, or its YouTube ID, to find its lyrics. To stop that, turn on both **Private Session** and **Strict Private Session** in **Settings › Privacy**. Internal `local:` and `subsonic:` track IDs are never sent to `SimpMusic`.
- **Last.fm, ListenBrainz, and Discord** get the song you are playing, but only if you turn them on. Failed scrobbles are queued locally in an owner-only (`0600`) file (`pending-scrobbles.json`) on your Mac so they can retry later; disabling scrobbling stops new uploads.
- **Translating lyrics** happens on your Mac with Apple's translation once you let it download the language. When Apple can't translate them or the language is not downloaded, the text of the lyrics goes to Google Translate. To stop that, turn on **Translate Without Google** in **Settings › Lyrics**. A strict Private Session stops it too. Finished translations are kept on your Mac, except those made during a Private Session.
- **How lyrics are pronounced** is worked out on your Mac.
- **Karaoke microphone & recordings** stay on your Mac. KresMusic does not upload your voice.
- **Song Recognition** works by launching an optional user-installed Apple Shortcut (`Recognize with KresMusic`), which uses Apple's built-in music recognition on your Mac and returns the matched title/artist via a local `kresmusic://recognize?q=...` link when you explicitly trigger Recognize Song (`⌃⌥⇧F`). KresMusic itself never uploads microphone audio to any server.
- **Subsonic / Navidrome servers** connect only to the server URL you configure (HTTPS required for remote hosts); credentials are stored locally in an owner-only (`0600`) file excluded from backups on your Mac, and auth parameters are stripped from Party/TV/Discord outputs.
- **Importing a playlist** opens the link you paste on Apple's or Spotify's site, or parses a local Exportify CSV / M3U / M3U8 / PLS / XSPF file directly on your Mac (only search queries for matching songs go to YouTube Music).
- **Apple** gets the title and artist of a song to find its moving cover, while the full-screen player is open or the song is on your lock screen. A switch in Settings turns that off.
- **A volunteer-run list** of moving covers (`vivimusicanvas.mkmdevilmi.workers.dev`) is downloaded when Apple has none. No song is named to it, but its server sees your network address. The same switch turns it off.
- **The lock screen** shows the title, artist, and cover of your song to anyone who can see your Mac, but only if you turn on **Settings › Lock Screen**. It shows nothing during a Private Session. KresMusic can tell that a key was pressed there, but not which one.
- **The phone remote** is off by default. When it is on, only phones you pair can connect.
- **Party guests** can search and add songs only while a party is running. The app forgets them, and the code, when it ends.
- **Update checks** ask GitHub once a day and send nothing about you. Nothing installs by itself.

## 2. Voluntary Donations

KresMusic is 100% free and open source. If you optionally choose to make a voluntary donation through a third-party payment page (such as Stripe):
- **Stripe** processes your donation and collects billing details under Stripe's own privacy policy. KresMusic never sees or stores your card number.
- The KresMusic app itself does not connect to any payment server.

## 3. Your Data Rights (PDPA / GDPR)

| Data | Purpose | Legal Basis | Retention |
| --- | --- | --- | --- |
| Local app data (queue, Replay, sign-in, cached translations) | Play music and remember your settings on your Mac | Stored locally on your device | Until you clear it or delete the app |
| Voluntary donation receipt (via Stripe, only if you donate) | Payment processing & accounting records | Consent / legal obligation | Per payment processor & tax law |

- **Data Controller:** PhxpL (independent developer, Thailand).
- Depending on where you live (including under Thailand's Personal Data Protection Act B.E. 2562 and the EU GDPR), you may request access to, correction of, export of, or deletion of personal data we hold. Local app data can be deleted directly on your Mac at any time.

To make a privacy request or report a security issue, email **`psph268@gmail.com`**, follow [SECURITY.md](../SECURITY.md), or contact us via `https://github.com/PhxpL/Kres-Music`.
