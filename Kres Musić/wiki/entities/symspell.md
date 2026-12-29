---
type: entity
title: SymSpell
tags: [spelling-correction, algorithms, open-source]
related: []
created: 2026-12-24
updated: 2026-12-24
sources: ["Search_research.md"]
---

# SymSpell

SymSpell is a fast, MIT-licensed spelling correction algorithm based on symmetric delete spelling correction. 

## Application and Limitations
In the context of the search research, SymSpell was evaluated for local device search correction. However, because it requires an explicit word list and is not verified for Thai typography (which lacks word spaces), it was replaced by a simplified one-letter-slip check and substring matching for Thai text.