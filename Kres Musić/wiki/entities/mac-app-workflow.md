---
type: entity
title: Mac App Workflow
created: 2026-12-24
updated: 2026-12-24
tags: [github-actions, ci-cd, macos, automation]
related: [kresmusic]
sources: ["HANDOFF.md"]
---

# Mac App Workflow

The Mac App Workflow is a GitHub Actions automation defined in `.github/workflows/mac-app.yml` within the [[kresmusic]] repository.

## Purpose

Because development environments running on Linux cannot compile native macOS applications, this workflow executes builds on macOS runners hosted by GitHub Actions. Developers push changes to GitHub and download the resulting `KresMusic-app` artifact directly from completed workflow runs.