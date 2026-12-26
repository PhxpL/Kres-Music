# Privacy Policy

**Effective date:** December 25, 2026

KresMusic has no analytics or tracking servers of its own. Your sign-in, your queue, and your Replay history stay on your Mac.

## 1. Music, Lyrics & Optional Features (On-Device & Third Parties)

It has to talk to a few other services to play music and find lyrics. Here is what goes where:

- **YouTube Music** is where the music comes from, so Google can see what you search for and play.
- **Sign-in** happens on Google's own page. The session stays on your Mac, in a file only your user account can read (`0600`), and signing out deletes it.
- **Listening history** for Replay stays on your Mac. You can clear it at any time.
- **Your queue** is kept on your Mac, so the next launch goes on where you stopped. Nothing is saved during a Private Session.
- **Lyrics sites** get the title, artist, album, and length of a song, or its YouTube ID, to find its lyrics. To stop that, turn on both **Private Session** and **Strict Private Session** in **Settings › Privacy**.
- **Last.fm, ListenBrainz, and Discord** get the song you are playing, but only if you turn them on.
- **Translating lyrics** happens on your Mac with Apple's translation once you let it download the language. When Apple can't translate them or the language is not downloaded, the text of the lyrics goes to Google Translate. To stop that, turn on **Translate Without Google** in **Settings › Lyrics**. A strict Private Session stops it too. Finished translations are kept on your Mac, except those made during a Private Session.
- **How lyrics are pronounced** is worked out on your Mac.
- **Karaoke microphone & recordings** stay on your Mac. KresMusic does not upload your voice.
- **Importing a playlist** opens the link you paste on Apple's or Spotify's site.
- **Apple** gets the title and artist of a song to find its moving cover, while the full-screen player is open or the song is on your lock screen. A switch in Settings turns that off.
- **A volunteer-run list** of moving covers (`vivimusicanvas.mkmdevilmi.workers.dev`) is downloaded when Apple has none. No song is named to it, but its server sees your network address. The same switch turns it off.
- **The lock screen** shows the title, artist, and cover of your song to anyone who can see your Mac, but only if you turn on **Settings › Lock Screen**. It shows nothing during a Private Session. KresMusic can tell that a key was pressed there, but not which one.
- **The phone remote** is off by default. When it is on, only phones you pair can connect.
- **Party guests** can search and add songs only while a party is running. The app forgets them, and the code, when it ends.
- **Update checks** ask GitHub once a day and send nothing about you. Nothing installs by itself.

## 2. KresMusic Pro Payments & License Keys

When you purchase **KresMusic Pro**:

- **Stripe** processes your payment and collects billing details (such as your email address and payment method) under Stripe's own privacy policy. KresMusic never sees or stores your card number.
- **Key delivery** uses an automated script running via Gmail / Google Apps Script to read paid Stripe Checkout Sessions and email your signed license key to the checkout email address.
- **License verification & activation:** The KresMusic app verifies your license key locally on your Mac using Ed25519 cryptography (so it works offline). When online and configured, clicking **Unlock** sends only the pseudonymous numeric order ID (linked to your purchase record) (never your raw license key or music activity) to the KresMusic license delivery script to record activation status for support and refund verification.

## 3. Your Data Rights (PDPA / GDPR)

| Data | Purpose | Legal Basis | Retention |
| --- | --- | --- | --- |
| Checkout email & order reference (via Stripe & Gmail delivery script) | Issue & resend your KresMusic Pro license key; handle 48-hour refund requests | Contract performance | As long as needed for support, accounting, and tax law |
| Local app data (queue, Replay, sign-in, cached translations) | Play music and remember your settings on your Mac | Stored locally on your device | Until you clear it or delete the app |

- **Data Controller:** PhxpL (independent developer, Thailand).
- Depending on where you live (including under Thailand's Personal Data Protection Act B.E. 2562 and the EU GDPR), you may request access to, correction of, export of, or deletion of personal data we hold in connection with a Pro purchase email. Local app data can be deleted directly on your Mac at any time.

To make a privacy request or report a security issue, email **`psph268@gmail.com`**, follow [SECURITY.md](../SECURITY.md), or contact us via `https://github.com/PhxpL/KresMusic`.
