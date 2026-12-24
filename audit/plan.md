# Audit plan

**User's order, 2026-12-24 (replaces "three rounds"):** audit ONE time only: one round of audit, report, fixes and verification, then the final report. No Round 2 or 3. The job is complete when progress.md says `ROUND 1 COMPLETE`.

Made with superpowers:writing-plans. The brief approves running it without a review stop.

**Order in each round:** iPhone, then iPad, then Mac. Then report, fixes (shared tokens first), and verification.

**One fresh reviewer agent for each screen** in inventory.md, one at a time on a device. Two run together only when
each has its own simulator. Every reviewer follows [reviewer-brief.md](reviewer-brief.md), never sees earlier scores,
and saves its findings file before the next one starts. A file without screenshots, a filled checklist or the three
audit skills is sent back.

**Devices:** simulators made for this audit (`KresAudit ...`), so the user's own simulators stay as they are.

**Constraints:** no bug fixes, no pushing, no new gradients, no light theme, no layout redesign, never the real app
or its data, no credentials, nothing destructive beyond the confirm step.
**Frame rate:** the simulator and this 60 Hz MacBook Air prove nothing about 120 Hz: mark `needs device check`.

**User's order, 2026-12-24:** only iPhone 18 Pro and iPad Pro M5 (13-inch used). Smallest and largest sizes are not tested.
