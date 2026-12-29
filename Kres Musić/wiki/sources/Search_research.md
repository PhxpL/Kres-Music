---
type: source
title: "Research: better song search"
tags: [search, ux, ranking, personalization, ios, swift]
related: [app-state-update-search-query, track-matcher-swift, symspell, most-popular-completion, shokouhi-2013-personalized-qac, cai-2014-time-sensitive-qac]
created: 2026-12-24
updated: 2026-12-24
authors: []
year: 2026
url: ""
venue: ""
sources: ["Search_research.md"]
---

# Research: better song search

## Source Information
- **Written:** 2026-12-24
- **Status:** Steps 1 to 4 are built (2026-12-24). Step 5 replaced SymSpell with a simplified one-letter-slip check. Local Library files are not searched due to lack of direct list playback. The 30-search evaluation check has not been run.

## Current Search Behavior
`AppState.updateSearchQuery` waits 220 ms after the last key, then queries YouTube Music for suggestions and results simultaneously, presenting results in YouTube's native order.

### Weaknesses Identified
1. **Network Latency:** Nothing appears until the network responds.
2. **UI Flashing:** Each new letter empties the result list, causing screen flashing.
3. **Ignored Local History:** Play history is not utilized while typing; recent searches appear only when the input field is empty.
4. **Lack of Play Frequency Ranking:** Frequently played songs receive no rank elevation.
5. **Excluded Local Files:** Downloaded and local songs are excluded from search.

## Proposed Improvement Plan
1. **Instant Local Device Matching:** Match input against play history, liked songs, and downloads while typing, displaying hits above online results. Reuse `MatchText` in `TrackMatcher.swift` (ignores accents, "(Remastered)", and "feat.").
2. **Non-Flashing UI State:** Maintain old results dimmed until new results arrive. Cache the last 20 answers in memory for instant responsiveness when deleting characters.
3. **Personalized Ranking Formula:** Combine YouTube's base order with a decaying personal play history score:
   $$\text{score} = \frac{1}{10 + \text{position in YouTube's list}} + w \times \text{personal}$$
   $$\text{personal} = \sum_{\text{plays}} 0.5^{(\text{age in days} / 30)}$$
   A play today counts as 1; a play a month ago counts as 0.5. A small initial weight $w$ ensures exact title matches from YouTube are never improperly demoted.
4. **Personalized Query Suggestions:** Prioritize past searches starting with the typed query based on frequency and recency, followed by YouTube suggestions (`MostPopularCompletion` baseline combined with personal history).
5. **Device Spelling Correction:** Evaluate [[symspell]] (fast, MIT-licensed). Note that SymSpell requires a word list and is unverified for Thai text (which lacks word spaces); for Thai, substring matching is used instead.

## Evaluation Methodology
Record 30 benchmark searches and target songs, measuring the position of the target song and time-to-appearance before and after implementation.

## Referenced Sources
- [Shokouhi, Learning to personalize query auto-completion (SIGIR 2013)](https://www.microsoft.com/en-us/research/wp-content/uploads/2013/01/SIGIR2013-Shokouhi-PersonalizedQAC.pdf)
- [Cai et al., time-sensitive personalized query auto-completion (CIKM 2014)](https://staff.fnwi.uva.nl/m.derijke/content/publications/cikm2014-fp-qac.pdf)
- [Autosuggest ranking, a practical summary](https://frutik.github.io/awesome-search/Articles/Autosuggest-Ranking)
- [SymSpell](https://github.com/wolfgarbe/SymSpell)