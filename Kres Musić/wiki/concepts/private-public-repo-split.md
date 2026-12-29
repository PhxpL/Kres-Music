---
type: concept
title: Private-Public Repository Split
created: 2026-12-24
updated: 2026-12-24
tags: [repository-management, security, workflow]
related: [kresmusic, kresmusic-private]
sources: ["HANDOFF.md"]
---

# Private-Public Repository Split

Private-Public Repository Split is a repository organization strategy used in [[kresmusic]] to separate source code from non-code assets, large media, screenshots, and private files.

## Mechanics

- **Public Repository (`[[kresmusic]]`):** Houses open-source code, branches, and code workflows under strict secret-isolation rules.
- **Private Repository (`[[kresmusic-private]]`):** Stores 1,280 non-code files, launch assets, and local documentation removed from the working tree to preserve disk space while maintaining secure remote backups.