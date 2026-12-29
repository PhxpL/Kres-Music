---
type: entity
title: KresMusic
tags: [kresmusic, project, music, repository, product, ios, music-app, swiftui, macos, swift, rust, youtube-music, client]
related: ["design-research", "app-network", "rush-theme-swift", "sources/README.md"]
created: 2026-12-24
updated: 2026-12-24
sources: ["AGENTS.md", "Design_research.md", "README.md"]
---

# KresMusic

## Overview

KresMusic is a software project and target [[iOS]] music application that is transitioning from local storage on the owner's Mac to GitHub-hosted repositories due to local storage constraints. Additionally, it is described as a free, open-source native macOS player for YouTube Music built with SwiftUI and a Rust backend. Designed for Apple silicon running macOS 26 or later, it offers desktop integration, word-by-word synchronized lyrics, advanced audio controls, collaborative Party Mode, and cross-platform playlist importing while maintaining a zero-server, privacy-first design. It is currently undergoing design and code audits regarding SwiftUI layout, touch target accessibility, and [[liquid-glass-ui-pattern]] integration.

## Repositories and Infrastructure

- **Public Code Repository**: `https://github.com/PhxpL/KresMusic` holds the primary project codebase.
- **Private Repository**: `PhxpL/KresMusic-private` is designated for non-code extra files that must be kept separate from the public repository.
- **Active Development Branch**: Work centers around the `design/audit-2026-12-24` branch, serving as the base for new branches.
- **Build Automation**: Mac app builds are compiled via GitHub Actions (`.github/workflows/mac-app.yml`), generating the `KresMusic-app` artifact to prevent local storage consumption on developer hardware.

## Design and Code Audits

Recent design research audits ([[Design_research]]) identified several areas for improvement in KresMusic, including:
- Player bar layout overlaps
- Contrast compliance for empty player states (`FloatingGlassPlayerBar.swift`)
- Text clipping at accessibility sizes
- Missing ProMotion refresh rate configurations (`CADisableMinimumFrameDurationOnPhone`)
- Corner radius token consistency