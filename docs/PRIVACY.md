# What stays private

KresMusic has no servers of its own, and it does not track you. Your sign-in, your queue and your Replay history stay on your Mac.

It does have to talk to a few other services to play music and find lyrics. Here is what goes where.

- **YouTube Music** is where the music comes from, so Google can see what you search for and play.
- **Sign-in** happens on Google's own page. The session stays on your Mac, in a file only your user account can read, and signing out deletes it.
- **Listening history** for Replay stays on your Mac. You can clear it at any time.
- **Your queue** is kept on your Mac, so the next launch goes on where you stopped. Nothing is saved during a Private Session.
- **Lyrics sites** get the title, artist, album and length of a song, or its YouTube ID, to find its lyrics. To stop that, turn on both **Private Session** and **Strict Private Session** in **Settings › Privacy**.
- **Last.fm, ListenBrainz and Discord** get the song you are playing, but only if you turn them on.
- **Translating lyrics** happens on your Mac with Apple's translation, once you have let it download the language. When Apple can't translate them, or the language is not downloaded, the text of the lyrics goes to Google Translate. To stop that, turn on **Translate Without Google** in **Settings › Lyrics**. A strict Private Session stops it too. Finished translations are kept on your Mac, except those made during a Private Session.
- **How lyrics are pronounced** is worked out on your Mac.
- **Importing a playlist** opens the link you paste on Apple's or Spotify's site.
- **Apple** gets the title and artist of a song to find its moving cover, while the full-screen player is open or the song is on your lock screen. A switch in Settings turns that off.
- **A volunteer-run list** of moving covers (`vivimusicanvas.mkmdevilmi.workers.dev`) is downloaded when Apple has none. No song is named to it, but its server sees your network address. The same switch turns it off.
- **The lock screen** shows the title, artist and cover of your song to anyone who can see your Mac, but only if you turn on **Settings › Lock Screen**. It shows nothing during a Private Session. KresMusic can tell that a key was pressed there, but not which one.
- **The phone remote** is off by default. When it is on, only phones you pair can connect.
- **Party guests** can search and add songs only while a party is running. The app forgets them, and the code, when it ends.
- **Update checks** ask GitHub once a day and send nothing about you. Nothing installs by itself.

Found a security problem? Please follow [SECURITY.md](../SECURITY.md) instead of opening an issue.
