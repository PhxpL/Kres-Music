---
type: entity
title: AppState.updateSearchQuery
tags: [search, architecture, swift, ui]
related: [track-matcher-swift]
created: 2026-12-24
updated: 2026-12-24
sources: ["Search_research.md"]
---

# AppState.updateSearchQuery

`AppState.updateSearchQuery` is a core application method responsible for processing search query input updates, enforcing debounce delays (220 ms), and dispatching requests to external music providers such as YouTube Music.

## Functionality and Improvements
- **Debouncing:** Waits 220 ms after the last keypress before triggering network requests.
- **UI Preservation:** Proposed and implemented memory caching of the last 20 answers to display dimmed prior results during latency, preventing screen flashing.
- **Local Fusion:** Integrates local device history, downloads, and liked songs alongside online catalog results.