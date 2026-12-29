---
type: entity
title: Design Audit Branch (design/audit-2026-12-24)
tags: [kresmusic, git, branch, design-audit, ci, github, workflow]
related: ["kresmusic", "github-cli", "sources/HANDOFF.md"]
created: 2026-12-24
updated: 2026-12-24
sources: ["HANDOFF.md"]
---

# Design Audit Branch (`design/audit-2026-12-24`)

## Overview

`design/audit-2026-12-24` is the active development and audit branch in `PhxpL/KresMusic` (`HEAD` at commit `19fc3126ee23a218279fb500d1d05c290f6bdbe3`, short hash `19fc312`, synced with `origin/design/audit-2026-12-24`). It serves as the primary base branch for ongoing online coding work after transitioning the project from local Mac storage to GitHub.

## Key Commits

Recent history on `design/audit-2026-12-24`:

- `19fc312` — `docs: tell coding agents that the project lives on GitHub [skip ci]` (adds `.agents/workflows/move-to-github.md` and updates `AGENTS.md`).
- `b1948eb` — `ci: build a downloadable Mac app on every branch push`.
- `4b71f51` — `feat: player redesign, on-device search ranking and the signed-in playback fix`.
- `d77666d` — `docs: design audit findings for 23 iPhone and 2 iPad screens`.
- `a259476` — `docs: score the nine items of the new brief`.

## Files & CI Workflow

According to `HANDOFF.md`, this branch includes:

- `AGENTS.md` — instructions for coding agents noting the repository lives on GitHub.
- `.agents/workflows/move-to-github.md` — workflow documenting the move to GitHub.
- `.github/workflows/mac-app.yml` — GitHub Actions workflow that builds a downloadable `KresMusic-app` artifact on branch pushes so macOS builds do not depend on local storage or Linux environments.

## Usage Rules

- Base new online coding work on `design/audit-2026-12-24` or a branch created from it.
- Commit and push all work.
- Ask before pushing to `main`, publishing a release, or deleting anything.
- Never place private repo (`PhxpL/KresMusic-private`) files, secrets, or personal data in the public repository.
