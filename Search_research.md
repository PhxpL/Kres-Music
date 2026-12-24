# Research: better song search

Written 2026-12-24. The sources were read as web search summaries, not in full. Steps 1 to 4 are built (2026-12-24). For step 5, a small one-letter-slip check replaced SymSpell, so nothing new is added to the app. Local Library files are not searched, because the app has no way to play them from a list. The 30-search check has not been run.

## How search works now

`AppState.updateSearchQuery` waits 220 ms after the last key, then asks YouTube Music for suggestions and results at the same time. The results are shown in YouTube's order.

Weak points:

1. Nothing appears until the network answers.
2. Each new letter empties the result list, so the screen flashes.
3. Your own history is not used while you type. Recent searches show only when the field is empty.
4. Songs you play often are not ranked any higher.
5. Downloaded and local songs are not searched from this field (to be confirmed before building).

YouTube already handles spelling, popularity and Thai text. The app cannot see its catalog, so it should not try to replace that ranking. It should add what YouTube does not do here: answer at once, and favor what you play.

## Plan, in order of value

**1. Answer at once from the device.** While typing, match the text against your play history, liked songs and downloads, and show the hits above the online results. Reuse `MatchText` in `TrackMatcher.swift`, which already ignores accents, "(Remastered)" and "feat.".

**2. Do not empty the list.** Keep the old results, dimmed, until the new ones arrive. Keep the last 20 answers in memory, so deleting a letter is instant.

**3. Rank your favorites higher.** Keep YouTube's order as the base and add a personal score:

    score  = 1 / (10 + position in YouTube's list) + w * personal
    personal = sum over your plays of this song of 0.5 ^ (age in days / 30)

The second line means a play today counts 1 and a play a month ago counts 0.5. Start with a small `w`, so that an exact title match from YouTube is never pushed down.

**4. Suggest your own searches first.** Order earlier searches that start with the typed text by how often and how recently you chose them, then add YouTube's suggestions. Ranking by past frequency is the standard baseline (MostPopularCompletion), and personal history is among the most useful extra signals.

**5. Spelling correction, only for the device search.** SymSpell is a fast, MIT-licensed method. It needs a word list, and it is not verified for Thai, which has no spaces between words. For Thai, match any part of the text instead.

## How to check that it helps

Write down 30 searches and the song wanted for each. Before and after, record the position of the wanted song and the time until it appears.

## Sources

- [Shokouhi, Learning to personalize query auto-completion (SIGIR 2013)](https://www.microsoft.com/en-us/research/wp-content/uploads/2013/01/SIGIR2013-Shokouhi-PersonalizedQAC.pdf)
- [Cai et al., time-sensitive personalized query auto-completion (CIKM 2014)](https://staff.fnwi.uva.nl/m.derijke/content/publications/cikm2014-fp-qac.pdf)
- [Autosuggest ranking, a practical summary](https://frutik.github.io/awesome-search/Articles/Autosuggest-Ranking)
- [SymSpell](https://github.com/wolfgarbe/SymSpell)

The score formulas are my suggestion and are not taken from these sources.
