# Progress

**User's order, 2026-12-24 (replaces "three rounds"):** audit ONE time only: one round of audit, report, fixes and verification, then the final report. No Round 2 or 3. The job is complete when progress.md says `ROUND 1 COMPLETE`.

- Round: 1
- Phase: 2 (audit)
- Platform / screen: iPhone, all 36 screens running through the design-audit-screens workflow, two lanes; finished ones have a file in round-1/findings/iphone
- Last done: Phases 0 and 1; controls.md, inventory.md, plan.md
- Next action: iPhone 18 Pro audit restarted (round-1/iphone-args.json); when it ends start iPad Pro 13 M5 (round-1/ipad-args.json), then Mac
- Branch: design/audit-2026-12-24 (first commit a1e0edd = earlier bug fixes, apart from the design work)
- Mac test copy: only with CFFIXED_USER_HOME set. Never open the real app.
- First job of Phase 4, before design fixes: repair the two regressions of a1e0edd (BUG-001, BUG-002)
- User's order, 2026-12-24: do not sign in. All three rounds run signed out; signed-in states are reported as not tested
- User's order, 2026-12-24: keep going until all three rounds are done, no pauses between parts
- When the audit ends: move round-1/findings to audit/findings/, the report is audit/REPORT.md (paths from the new brief)
