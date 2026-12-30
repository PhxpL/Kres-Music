use kres_domain::CoreError;
use kres_store::{KresStore, PlayEventRecord, now_unix_secs};
use serde::{Deserialize, Serialize};
use std::collections::HashMap;

/// Minimum play duration (ms) for a listen to qualify for Replay stats.
pub const MIN_QUALIFIED_LISTEN_MS: u64 = 30_000;

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct ReplayEntry {
    pub key: String,
    pub label: String,
    pub subtitle: Option<String>,
    pub play_count: u32,
    pub total_ms: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct ReplaySummary {
    pub total_plays: u32,
    pub total_minutes: u64,
    pub top_tracks: Vec<ReplayEntry>,
    pub top_artists: Vec<ReplayEntry>,
}

/// Input describing a single track listening session for Replay qualification.
#[derive(Debug, Clone, Copy)]
pub struct PlayEventInput<'a> {
    pub track_id: &'a str,
    pub source: &'a str,
    pub title: &'a str,
    pub artist: Option<&'a str>,
    pub album: Option<&'a str>,
    pub listened_ms: u64,
    pub completed: bool,
    pub private_session: bool,
}

/// Replay / listening stats recorder and aggregator (clean-room).
pub struct StatsService;

impl StatsService {
    /// Records a listening event if it meets qualification (`>=30s` or `completed`)
    /// and Private Session is off.
    pub fn record_play(store: &KresStore, input: &PlayEventInput<'_>) -> Result<bool, CoreError> {
        if input.private_session
            || (!input.completed && input.listened_ms < MIN_QUALIFIED_LISTEN_MS)
        {
            return Ok(false);
        }
        store.insert_play_event(&PlayEventRecord {
            track_id: input.track_id.to_string(),
            source: input.source.to_string(),
            title: input.title.to_string(),
            artist: input.artist.map(str::to_string),
            album: input.album.map(str::to_string),
            started_at: now_unix_secs(),
            listened_ms: input.listened_ms,
            completed: input.completed,
        })?;
        Ok(true)
    }

    /// Computes Replay summary over the last `days` (0 = all time) by streaming rows
    /// directly from SQLite without materializing a `Vec<PlayEventRecord>`.
    pub fn compute_replay(
        store: &KresStore,
        days: u32,
        limit: usize,
    ) -> Result<ReplaySummary, CoreError> {
        let since = if days == 0 {
            0
        } else {
            now_unix_secs().saturating_sub(i64::from(days) * 86_400)
        };
        let mut acc = ReplayAccumulator::default();
        store.for_each_play_event_since(since, |track_id, title, artist, listened_ms| {
            acc.record(track_id, title, artist, listened_ms);
        })?;
        Ok(acc.finish(limit))
    }
}

struct ReplayAgg {
    label: String,
    subtitle: Option<String>,
    play_count: u32,
    total_ms: u64,
}

#[derive(Default)]
struct ReplayAccumulator {
    track_map: HashMap<String, ReplayAgg>,
    artist_map: HashMap<String, ReplayAgg>,
    lower_buf: String,
    total_plays: u64,
    total_ms: u64,
}

impl ReplayAccumulator {
    fn record(&mut self, track_id: &str, title: &str, artist: Option<&str>, listened_ms: u64) {
        self.total_plays = self.total_plays.saturating_add(1);
        self.total_ms = self.total_ms.saturating_add(listened_ms);

        if let Some(t) = self.track_map.get_mut(track_id) {
            t.play_count = t.play_count.saturating_add(1);
            t.total_ms = t.total_ms.saturating_add(listened_ms);
        } else {
            self.track_map.insert(
                track_id.to_string(),
                ReplayAgg {
                    label: title.to_string(),
                    subtitle: artist.map(str::to_string),
                    play_count: 1,
                    total_ms: listened_ms,
                },
            );
        }

        if let Some(artist) = artist.filter(|s| !s.is_empty()) {
            lowercase_into(artist, &mut self.lower_buf);
            if let Some(a) = self.artist_map.get_mut(self.lower_buf.as_str()) {
                a.play_count = a.play_count.saturating_add(1);
                a.total_ms = a.total_ms.saturating_add(listened_ms);
            } else {
                self.artist_map.insert(
                    self.lower_buf.clone(),
                    ReplayAgg {
                        label: artist.to_string(),
                        subtitle: None,
                        play_count: 1,
                        total_ms: listened_ms,
                    },
                );
            }
        }
    }

    fn finish(self, limit: usize) -> ReplaySummary {
        let top_tracks = select_top_entries(self.track_map, limit);
        let top_artists = select_top_entries(self.artist_map, limit);

        ReplaySummary {
            total_plays: u32::try_from(self.total_plays).unwrap_or(u32::MAX),
            total_minutes: self.total_ms / 60_000,
            top_tracks,
            top_artists,
        }
    }
}

fn select_top_entries(map: HashMap<String, ReplayAgg>, limit: usize) -> Vec<ReplayEntry> {
    if limit == 0 || map.is_empty() {
        return Vec::new();
    }
    let cmp = |a: &ReplayEntry, b: &ReplayEntry| {
        b.total_ms
            .cmp(&a.total_ms)
            .then(b.play_count.cmp(&a.play_count))
    };
    let mut entries: Vec<ReplayEntry> = map
        .into_iter()
        .map(|(key, agg)| ReplayEntry {
            key,
            label: agg.label,
            subtitle: agg.subtitle,
            play_count: agg.play_count,
            total_ms: agg.total_ms,
        })
        .collect();
    if entries.len() > limit {
        entries.select_nth_unstable_by(limit, cmp);
        entries.truncate(limit);
    }
    entries.sort_unstable_by(cmp);
    entries
}

fn lowercase_into(input: &str, buf: &mut String) {
    buf.clear();
    if input.is_ascii() {
        buf.reserve(input.len());
        for b in input.bytes() {
            buf.push(b.to_ascii_lowercase() as char);
        }
    } else {
        for ch in input.chars() {
            for lc in ch.to_lowercase() {
                buf.push(lc);
            }
        }
    }
}

pub fn aggregate_events(events: &[PlayEventRecord], limit: usize) -> ReplaySummary {
    let mut acc = ReplayAccumulator::default();
    for ev in events {
        acc.record(
            &ev.track_id,
            &ev.title,
            ev.artist.as_deref(),
            ev.listened_ms,
        );
    }
    acc.finish(limit)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn skips_short_and_private_plays() {
        let store = KresStore::open_in_memory().unwrap();
        let make = |listened_ms, completed, private_session| PlayEventInput {
            track_id: "a",
            source: "yt",
            title: "Song",
            artist: Some("Art"),
            album: None,
            listened_ms,
            completed,
            private_session,
        };
        assert!(!StatsService::record_play(&store, &make(5_000, false, false)).unwrap());
        assert!(!StatsService::record_play(&store, &make(180_000, true, true)).unwrap());
        assert!(StatsService::record_play(&store, &make(60_000, false, false)).unwrap());
        assert!(StatsService::record_play(&store, &make(120_000, true, false)).unwrap());

        let replay = StatsService::compute_replay(&store, 30, 10).unwrap();
        assert_eq!(replay.total_plays, 2);
        assert_eq!(replay.total_minutes, 3);
        assert_eq!(replay.top_tracks[0].label, "Song");
        assert_eq!(replay.top_artists[0].label, "Art");

        let events = store.list_play_events_since(0).unwrap();
        assert_eq!(replay, aggregate_events(&events, 10));
    }

    #[test]
    fn groups_unicode_artist_names_case_insensitively() {
        let store = KresStore::open_in_memory().unwrap();
        assert!(
            StatsService::record_play(
                &store,
                &PlayEventInput {
                    track_id: "t1",
                    source: "yt",
                    title: "Track 1",
                    artist: Some("Édith Piaf"),
                    album: None,
                    listened_ms: 60_000,
                    completed: true,
                    private_session: false,
                }
            )
            .unwrap()
        );
        assert!(
            StatsService::record_play(
                &store,
                &PlayEventInput {
                    track_id: "t2",
                    source: "yt",
                    title: "Track 2",
                    artist: Some("édith piaf"),
                    album: None,
                    listened_ms: 60_000,
                    completed: true,
                    private_session: false,
                }
            )
            .unwrap()
        );
        let replay = StatsService::compute_replay(&store, 0, 10).unwrap();
        assert_eq!(replay.top_artists.len(), 1);
        assert_eq!(replay.top_artists[0].play_count, 2);
        assert_eq!(replay.top_artists[0].total_ms, 120_000);
    }
}
