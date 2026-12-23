# Design items from the re-test of a1e0edd

For the report step of Round 1, to merge with the reviewers' findings. Reviewers must not read this file.

**iPad**
- Song Info is a tall sheet with a large blank top. Caused by the earlier fix: detents medium and large, TrackInfoSheet.swift.
- Audio Labs speed slider reads `0.3333333432674408` to accessibility tools; VoiceOver itself not checked.
- The icon capsule covers the Home title, the banner icon and the first cards; its icons have no text labels.
- Pill More Options (about 33 pt) and Sort Tracks (about 33x31 pt) measure small. Check the real finger area, 44 pt in code.
- Artists filter: one row, the rest of the page empty.
- "Skip Silence, Coming soon" row for something that does not exist.
- Stats for nerds shows `VISIONOS`.
- Full-screen Lyrics, portrait: the Close element spans the top bar (892x40), so its centre misses the button.
- Full screen, landscape: the close chevron slightly overlaps the clock.

**Mac**
- At 723 pt wide the bar has no shuffle, repeat, volume, AirPlay, Audio Labs, Mini Player or More.
- At the default size the title is cut and the scrubber is about half as wide as before a1e0edd.
- View menu has no sidebar toggle, Edit has no Find.
- "Even Out Volume" switch has no name; Clear Search is about 15x15.
- Artist page shows two loading indicators at once. Network footer shows internal version text.

**iPhone**
- The collapsed icon rail covers the end of the page: "Greatest Hits" on an artist, the first video title on Explore.
- The open capsule does not dim the page, and the page behind stays in the accessibility tree.
- Sort Tracks 32 pt; Close spans the bar on the Queue and Lyrics tabs; Close sits 4 px higher on Cover.
- No visible feedback after Copy Title; Play Next likewise from reading code.
- Labels: the filter button says only "Close"; "Start Party" against the visible "Party"; glass and seek sliders have no value.
- "Artist" appears twice on the artist page. The grid preview title overlaps the heading below.
- "Select a track to start…" is cut off. The queue shows about 2.5 rows before scrolling.
- Contrast was never measured.
