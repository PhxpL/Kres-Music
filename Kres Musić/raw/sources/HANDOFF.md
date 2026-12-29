# KresMusic handoff report (2026-12-24)

Written by Claude for the Antigravity agent. Check the facts before you change anything.

## Goal

The owner's Mac is low on storage. The work is moving to GitHub so that coding can happen online.

## Where things are

| What | Where |
|---|---|
| Code (public) | `PhxpL/KresMusic`, newest work on `design/audit-2026-12-24` (`19fc312`) |
| Files that are not code (private) | `PhxpL/KresMusic-private`, 1,280 files |
| Also pushed | `feature/iphone-tab-bar`, `release/v1.0.1`, `claude/project-thread-3dx6wu` |

## Done

1. Pushed the branches that existed only on the Mac.
2. Backed up the local-only files to the private repo and compared all 1,280 with the local copies.
3. Deleted `rust/target`, `.build` and `build` in the main folder and in the `party-mode`, `mobile-design` and `buttons-local` worktrees, and `promo-videos/node_modules`.
4. Deleted `promo-videos`, `launch`, `audit/round-1/screenshots` and `docs/qa/2026-12-24/shots` after checking each file against the private repo. Get them from there if needed.
5. Added `AGENTS.md`, `.agents/workflows/move-to-github.md` and `.github/workflows/mac-app.yml` to `design/audit-2026-12-24`.

## Not done

- **Mac build not proven.** Run `51607334441` of "Mac app" was still queued. Check with `gh run list -R PhxpL/KresMusic -L 3`.
- **Version 1.0.1 is not published.** Its DMG is in `.claude/worktrees/release-101/build`.
- `.claude/worktrees/release-101` still holds about 3.5 GB of `.build` and `rust/target`. The owner has not approved deleting them.
- `Kres Musić/` and the local agent settings are still on the Mac.
- A partial copy of the folder is in the owner's Google Drive at `Code_Project/KresMusic`. The upload was stopped, so do not rely on it.

## Online coding

- Code from `design/audit-2026-12-24` or a branch made from it.
- The Mac app cannot be built on Linux. Push, then download the `KresMusic-app` artifact from the "Mac app" run.

## Rules

- Commit and push all work.
- Ask before pushing to `main`, publishing a release, or deleting anything.
- Never put private repo files, secrets or personal data in the public repo.
