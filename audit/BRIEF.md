# KresMusic design audit and fix (iPhone, iPad, MacBook)

The user's brief of 2026-12-24, latest version. It replaces the earlier one. Re-read on resume.

Job: audit every screen and every control ONCE, fix all design issues, verify the changed screens. Do not stop to ask.

## Rules
- Fix design only: layout, spacing, color, type, glass, blur, animation, frame rate, hit targets, visual states, accessibility, UI text.
- Do not fix bugs or code errors. Log them in `audit/BUGS.md` (severity, device, steps, expected, actual, `file:line`, likely cause). If unsure, it is a bug. Changes must add none.
- No new features, libraries or unrelated refactoring. No push or deploy.
- Test data only. No real payments, messages, deletions or production changes. Mac app only as an isolated copy; never touch `~/Library/Application Support/KresMusic/`; re-check isolation after every relaunch.
- Blockers go to `audit/needs-my-decision.md`; skip and continue.
- A usage limit is a pause: keep `audit/progress.md` current, commit often, resume from it.
- Skills are required, also in subagents: superpowers:writing-plans; design:design-critique, design:accessibility-review, design:ux-copy, design:design-system; apple-design, apple-liquid-glass, liquid-glass, ios-, ipados-, macos-design-guidelines; frontend-design, caveman:surgical-patch for fixes; superpowers:verification-before-completion. Each findings file ends with `Skills called:`.
- Theme: follow `audit/theme.md`; no redesign, no new gradients, dark only. Theme decides color, type, tone; Apple decides material, controls, motion; the mobile design spec decides arrangement.
- Priorities: layout, animation, blur, 120 FPS (without a ProMotion device write `needs device check`, never "passed"; measure hitches with Instruments before and after).
- Apple Music is inspiration only: copy nothing, add no features.
- Platforms: iPhone upright; iPad is the iPhone layout, wider; MacBook is the reference.

## Steps
1. `audit/inventory.md`. 2. Audit, no code changes, one fresh reviewer per screen; click every control; empty, long, Thai, loading, error, offline, signed out and in; screenshots; start with `docs/qa/2026-12-24/`.
3. Score 1-5: theme, layout, hierarchy, type, consistency, feedback, accessibility, motion, Apple design. Pass: all 4+.
4. `audit/findings/<platform>/<screen>.md`. 5. `audit/REPORT.md`, merge duplicates, shared components first.
6. Fix on a new branch from `feature/mobile` (check it first). 7. Build and tests, a different agent re-checks with before/after shots, at most 3 attempts per finding.
8. Final summary: passed, failed, blocked, fixed, remaining, bug count, branch, everything not tested.

## Other orders from the same day
- Do not sign in (so signed-in states are "not tested").
- Only iPhone 18 Pro and iPad Pro M5 simulators.
- One audit round only.
