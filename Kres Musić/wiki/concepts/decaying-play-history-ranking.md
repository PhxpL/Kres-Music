---
type: concept
title: Decaying Play History Ranking
tags: [ranking, personalization, algorithm]
related: [shokouhi-2013-personalized-qac, cai-2014-time-sensitive-qac]
created: 2026-12-24
updated: 2026-12-24
sources: ["Search_research.md"]
---

# Decaying Play History Ranking

Decaying Play History Ranking is a scoring model that blends external platform ranking with a personal play history score weighted by temporal decay. 

## Formula
$$\text{score} = \frac{1}{10 + \text{position in YouTube's list}} + w \times \text{personal}$$
$$\text{personal} = \sum_{\text{plays}} 0.5^{(\text{age in days} / 30)}$$

This approach ensures recent plays carry more weight than older plays while keeping a small weight parameter $w$ so that authoritative external matches are not unfairly suppressed.