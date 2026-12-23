# Audit plan

Made with superpowers:writing-plans. The brief approves running it without a review stop.

**Order in each round:** iPhone, iPad, Mac audit; report; fixes, shared tokens first; verification with new reviewers.

**Reviewer groups, one fresh agent each, per platform** (they share a device, so one at a time per device;
the three devices run side by side):
- A: Home, Explore, Search, Library, Liked Music, Replay, Playlist, Album, Artist, menus, row actions, states
- B: player bar, pill, lyrics, queue, full-screen player, karaoke, audio, info and share sheets
- C: Settings, sign-in, import, sizes, accessibility modes, and on the Mac windows, menus, mini player, widget

**Constraints:** no bug fixes, no pushing, no new gradients, no light theme, no layout redesign, never the real app
or its data, no credentials, nothing destructive beyond the confirm step.
**Frame rate:** the simulator and this 60 Hz MacBook Air prove nothing about 120 Hz: mark `needs device check`.
