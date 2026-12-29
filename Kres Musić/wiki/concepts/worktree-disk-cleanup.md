---
type: concept
title: Worktree Disk Cleanup
created: 2026-12-24
updated: 2026-12-24
tags: [disk-management, git-worktrees, workflow]
related: [kresmusic]
sources: ["HANDOFF.md"]
---

# Worktree Disk Cleanup

Worktree Disk Cleanup is a storage management procedure executed to reclaim local disk space on constrained developer machines by systematically purging build artifacts across multiple Git worktrees.

## Application in KresMusic

During the transition to online GitHub development, local build directories (`rust/target`, `.build`, `build`, and `promo-videos/node_modules`) were deleted across the main working directory and active worktrees (`party-mode`, `mobile-design`, `buttons-local`), while retaining protected directories like `.claude/worktrees/release-101` pending owner approval.