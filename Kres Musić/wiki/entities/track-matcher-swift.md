---
type: entity
title: TrackMatcher.swift
tags: [swift, search, string-matching]
related: [app-state-update-search-query]
created: 2026-12-24
updated: 2026-12-24
sources: ["Search_research.md"]
---

# TrackMatcher.swift

`TrackMatcher.swift` is a Swift source file containing the `MatchText` logic utilized for string matching and normalization within the application.

## Role in Search
`TrackMatcher.swift` handles text comparisons by stripping accents, parenthetical suffixes such as `"(Remastered)"`, and featured artist markers (`"feat."`). It is reused for instant local device matching against play history, downloads, and liked songs.