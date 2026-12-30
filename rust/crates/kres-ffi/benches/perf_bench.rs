use criterion::{BenchmarkId, Criterion, criterion_group, criterion_main};
use kres_audio::SilenceDetector;
use kres_innertube::extract_tracks_from_search_bytes;
use kres_library::LibraryService;
use kres_lyrics::{parse_lrc, parse_simple_ttml};
use kres_stats::{StatsService, aggregate_events};
use kres_store::{KresStore, LocalTrackRecord, PlayEventRecord};
use std::hint::black_box;
use std::path::PathBuf;

fn build_innertube_search_json(num_items: usize) -> String {
    let mut items = Vec::with_capacity(num_items);
    for i in 0..num_items {
        items.push(format!(
            r#"{{
                "musicResponsiveListItemRenderer": {{
                    "trackingParams": "CAEQl98BIhMI{i:08}extra_padding_payload_for_realism_abcdef0123456789",
                    "playlistItemData": {{ "videoId": "vid_{i:06}" }},
                    "flexColumns": [
                        {{ "musicResponsiveListItemFlexColumnRenderer": {{ "text": {{ "runs": [{{ "text": "Song Title {i}", "navigationEndpoint": {{ "watchEndpoint": {{ "videoId": "vid_{i:06}" }} }} }}] }} }} }},
                        {{ "musicResponsiveListItemFlexColumnRenderer": {{ "text": {{ "runs": [{{ "text": "Artist Name {a}" }}, {{ "text": " • " }}, {{ "text": "Album {b}" }}] }} }} }}
                    ],
                    "thumbnail": {{
                        "musicThumbnailRenderer": {{
                            "thumbnail": {{
                                "thumbnails": [
                                    {{ "url": "https://lh3.googleusercontent.com/thumb_{i}=w60-h60", "width": 60, "height": 60 }},
                                    {{ "url": "https://lh3.googleusercontent.com/thumb_{i}=w120-h120", "width": 120, "height": 120 }}
                                ]
                            }}
                        }}
                    }},
                    "menu": {{
                        "menuRenderer": {{
                            "items": [
                                {{ "menuNavigationItemRenderer": {{ "text": {{ "runs": [{{ "text": "Start radio" }}] }} }} }},
                                {{ "menuServiceItemRenderer": {{ "text": {{ "runs": [{{ "text": "Play next" }}] }} }} }},
                                {{ "menuServiceItemRenderer": {{ "text": {{ "runs": [{{ "text": "Add to queue" }}] }} }} }}
                            ]
                        }}
                    }}
                }}
            }}"#,
            a = i % 15,
            b = i % 8,
        ));
    }
    format!(
        r#"{{
            "responseContext": {{ "serviceTrackingParams": [{{ "service": "GFEEDBACK", "params": [{{ "key": "logged_in", "value": "0" }}] }}] }},
            "contents": {{
                "tabbedSearchResultsRenderer": {{
                    "tabs": [{{
                        "tabRenderer": {{
                            "selected": true,
                            "content": {{
                                "sectionListRenderer": {{
                                    "contents": [{{
                                        "musicShelfRenderer": {{
                                            "title": {{ "runs": [{{ "text": "Songs" }}] }},
                                            "contents": [{}]
                                        }}
                                    }}]
                                }}
                            }}
                        }}
                    }}]
                }}
            }}
        }}"#,
        items.join(",")
    )
}

fn build_ttml_fixture(num_lines: usize) -> String {
    let mut xml = String::from(r#"<tt xmlns="http://www.w3.org/ns/ttml"><body><div>"#);
    for i in 0..num_lines {
        let start = i * 3;
        let end = start + 3;
        xml.push_str(&format!(
            r#"<p begin="00:{m:02}:{s:02}.000" end="00:{em:02}:{es:02}.000">"#,
            m = start / 60,
            s = start % 60,
            em = end / 60,
            es = end % 60,
        ));
        for w in 0..7 {
            let ws = start * 1000 + w * 380;
            let we = ws + 340;
            let word = if w == 3 {
                "rock &amp; roll"
            } else {
                "syllable"
            };
            xml.push_str(&format!(
                r#"<span begin="{ws}ms" end="{we}ms">{word}</span> "#
            ));
        }
        xml.push_str("</p>\n");
    }
    xml.push_str("</div></body></tt>");
    xml
}

fn build_play_events(n: usize) -> Vec<PlayEventRecord> {
    let unique_tracks = (n / 5).max(1);
    let unique_artists = (unique_tracks / 4).max(1);
    (0..n)
        .map(|i| {
            let t = i % unique_tracks;
            let a = i % unique_artists;
            PlayEventRecord {
                track_id: format!("vid_{t:05}"),
                source: "yt".into(),
                title: format!("Track Title {t}"),
                artist: Some(if a.is_multiple_of(7) {
                    format!("Édith Artist {a}")
                } else {
                    format!("Artist Name {a}")
                }),
                album: Some(format!("Album {}", a % 20)),
                started_at: 1_700_000_000 + i as i64,
                listened_ms: 180_000 + ((i % 90) as u64) * 1000,
                completed: true,
            }
        })
        .collect()
}

fn bench_silence_detector(c: &mut Criterion) {
    let mut group = c.benchmark_group("kres_audio/silence_detector");
    for &size in &[512usize, 4096] {
        let silent = vec![0.0_f32; size];
        let music: Vec<f32> = (0..size).map(|i| (i as f32 * 0.05).sin() * 0.35).collect();

        group.bench_with_input(BenchmarkId::new("silent", size), &silent, |b, buf| {
            let mut det = SilenceDetector::default();
            det.enabled = true;
            det.threshold_dbfs = -42.0;
            det.min_silence_ms = 250;
            b.iter(|| black_box(det.should_skip(black_box(buf), 20)));
        });

        group.bench_with_input(BenchmarkId::new("music", size), &music, |b, buf| {
            let mut det = SilenceDetector::default();
            det.enabled = true;
            det.threshold_dbfs = -42.0;
            det.min_silence_ms = 250;
            b.iter(|| black_box(det.should_skip(black_box(buf), 20)));
        });
    }
    group.finish();
}

fn bench_innertube_search(c: &mut Criterion) {
    let mut group = c.benchmark_group("kres_innertube/search_parse");
    for &count in &[30usize, 300] {
        let payload = build_innertube_search_json(count);
        group.bench_with_input(BenchmarkId::new("json_bytes", count), &payload, |b, raw| {
            let bytes = raw.as_bytes();
            b.iter(|| black_box(extract_tracks_from_search_bytes(black_box(bytes), 25).unwrap()));
        });
    }
    group.finish();
}

fn bench_ttml_parse(c: &mut Criterion) {
    let mut group = c.benchmark_group("kres_lyrics/parse_ttml");
    for &lines in &[60usize, 600] {
        let ttml = build_ttml_fixture(lines);
        group.bench_with_input(BenchmarkId::new("lines", lines), &ttml, |b, xml| {
            b.iter(|| black_box(parse_simple_ttml(black_box(xml))));
        });
    }
    group.finish();
}

fn bench_stats_aggregate(c: &mut Criterion) {
    let mut group = c.benchmark_group("kres_stats/aggregate_events");
    for &n in &[2_000usize, 20_000] {
        let events = build_play_events(n);
        group.bench_with_input(BenchmarkId::new("events", n), &events, |b, evs| {
            b.iter(|| black_box(aggregate_events(black_box(evs), 20)));
        });
    }
    group.finish();
}

fn bench_store_and_library(c: &mut Criterion) {
    let mut group = c.benchmark_group("kres_store/sqlite_queries");

    let store = KresStore::open_in_memory().unwrap();
    let folder_id = store.add_watched_folder("/bench/music").unwrap();
    let tracks: Vec<LocalTrackRecord> = (0..5_000)
        .map(|i| LocalTrackRecord {
            id: format!("local:{i:06}"),
            folder_id,
            file_path: format!("/bench/music/artist_{}/track_{i:06}.flac", i % 50),
            mtime: 1_700_000_000,
            title: format!("Song {:05} Title", (i * 7919) % 5_000),
            artist: Some(format!("Artist {}", i % 50)),
            album: Some(format!("Album {}", i % 100)),
            duration_ms: Some(210_000),
            codec: Some("flac".into()),
            sample_rate: Some(44100),
            bit_depth: Some(16),
            artwork_hash: None,
        })
        .collect();
    store.upsert_local_tracks_batch(&tracks).unwrap();

    for ev in build_play_events(5_000) {
        store.insert_play_event(&ev).unwrap();
    }

    group.bench_function("list_local_tracks_5k", |b| {
        b.iter(|| black_box(store.list_local_tracks().unwrap()));
    });

    group.bench_function("compute_replay_5k", |b| {
        b.iter(|| black_box(StatsService::compute_replay(&store, 0, 20).unwrap()));
    });

    // Benchmark incremental folder rescan on a real temp directory with 300 audio files
    let dir: PathBuf = std::env::temp_dir().join(format!("kres_bench_scan_{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&dir);
    for a in 0..10 {
        let artist_dir = dir.join(format!("Artist_{a}"));
        std::fs::create_dir_all(&artist_dir).unwrap();
        for t in 0..30 {
            std::fs::write(artist_dir.join(format!("Track_{t:02}.flac")), b"f").unwrap();
        }
    }
    let scan_store = KresStore::open_in_memory().unwrap();
    // Seed initial scan so we measure steady-state rescan
    LibraryService::scan_local_folder(&scan_store, &dir).unwrap();

    group.bench_function("rescan_unchanged_300_files", |b| {
        b.iter(|| black_box(LibraryService::scan_local_folder(&scan_store, &dir).unwrap()));
    });

    let _ = std::fs::remove_dir_all(&dir);
    group.finish();
}

fn bench_lrc_parse(c: &mut Criterion) {
    let mut group = c.benchmark_group("kres_lyrics/parse_lrc");
    for &lines in &[60usize, 600] {
        let mut lrc = String::with_capacity(lines * 72);
        for i in 0..lines {
            let secs = i * 3;
            let mins = secs / 60;
            let rem = secs % 60;
            lrc.push_str(&format!(
                "[{mins:02}:{rem:02}.12] <{mins:02}:{rem:02}.12>Hello <{mins:02}:{rem:02}.62>world <{mins:02}:{rem:02}.95>line {i}\n"
            ));
        }
        group.bench_with_input(BenchmarkId::new("lines", lines), &lrc, |b, raw| {
            b.iter(|| black_box(parse_lrc(black_box(raw))));
        });
    }
    group.finish();
}

criterion_group!(
    benches,
    bench_silence_detector,
    bench_innertube_search,
    bench_ttml_parse,
    bench_lrc_parse,
    bench_stats_aggregate,
    bench_store_and_library
);
criterion_main!(benches);
