use kres_domain::CoreError;
use kres_net::NetworkClient;
use serde::{Deserialize, Serialize};
use std::time::Duration;

/// Single syllable/word span for word-synced lyrics.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct LyricWord {
    pub text: String,
    pub start_ms: u64,
    pub end_ms: u64,
}

/// Normalized lyric line (supports word-sync, line-sync, and plain text).
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct LyricLine {
    pub time_ms: u64,
    pub end_ms: Option<u64>,
    pub text: String,
    pub is_background: bool,
    pub words: Vec<LyricWord>,
}

/// Query passed to the multi-provider lyrics waterfall.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct LyricsQuery {
    pub track_id: String,
    pub title: String,
    pub artist: String,
    pub album: Option<String>,
    pub duration_secs: Option<u32>,
}

/// Returned lyrics document from any provider.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct LyricsDocument {
    pub provider: String,
    /// "word", "line", or "plain"
    pub sync_type: String,
    pub lines: Vec<LyricLine>,
}

/// Translation result preserving original timestamps and word-progress envelope.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct TranslatedLyrics {
    pub source_lang: String,
    pub target_lang: String,
    pub already_in_target_lang: bool,
    pub lines: Vec<LyricLine>,
}

/// Private-use delimiter for batching lyric lines into a single translation request.
const BATCH_DELIMITER: &str = "\n\u{E000}\n";
/// Upper bound on URL-encoded query bytes per translation GET batch (avoids HTTP 414 on CJK/Thai).
const MAX_BATCH_ENCODED_BYTES: usize = 3500;
const BATCH_DELIMITER_ENCODED_LEN: usize = 15; // %0A + %EE%80%80 + %0A

#[derive(Deserialize)]
struct BetterLyricsResponse {
    ttml: Option<String>,
}

#[derive(Deserialize)]
struct LrcRedSearchResponse {
    #[serde(default)]
    hits: Vec<LrcRedHit>,
}

#[derive(Debug, Deserialize)]
struct LrcRedHit {
    title: Option<String>,
    name: Option<String>,
    artist: Option<String>,
    duration: Option<f64>,
    #[serde(rename = "durationMs")]
    duration_ms: Option<f64>,
    isrc: Option<String>,
}

#[derive(Deserialize)]
struct SimpMusicResponse {
    data: Option<Vec<SimpMusicItem>>,
}

#[derive(Deserialize)]
struct SimpMusicItem {
    #[serde(rename = "syncedLyrics")]
    synced_lyrics: Option<String>,
}

#[derive(Deserialize)]
struct LrclibResponse {
    #[serde(rename = "syncedLyrics")]
    synced_lyrics: Option<String>,
    #[serde(rename = "plainLyrics")]
    plain_lyrics: Option<String>,
}

/// Multi-provider lyrics repository (clean-room waterfall routed through `kres-net` proxy).
pub struct LyricsRepository;

impl LyricsRepository {
    /// Fetches lyrics concurrently across all 4 providers (`BetterLyrics`, `lrc.red`, `SimpMusic`, `LRCLIB`),
    /// returning the highest-priority hit immediately and cancelling remaining lower-priority requests.
    pub async fn fetch(net: &NetworkClient, query: &LyricsQuery) -> Option<LyricsDocument> {
        let client = net.client();
        let q = std::sync::Arc::new(query.clone());

        let c1 = client.clone();
        let q1 = q.clone();
        let h_better = tokio::spawn(async move { fetch_better_lyrics(&c1, &q1).await });

        let c2 = client.clone();
        let q2 = q.clone();
        let h_lrc_red = tokio::spawn(async move { fetch_lrc_red(&c2, &q2).await });

        let c3 = client.clone();
        let q3 = q.clone();
        let h_simp = tokio::spawn(async move { fetch_simp_music(&c3, &q3).await });

        let h_lrclib = tokio::spawn(async move { fetch_lrclib(&client, &q).await });

        if let Ok(Some(doc)) = h_better.await {
            h_lrc_red.abort();
            h_simp.abort();
            h_lrclib.abort();
            return Some(doc);
        }
        if let Ok(Some(doc)) = h_lrc_red.await {
            h_simp.abort();
            h_lrclib.abort();
            return Some(doc);
        }
        if let Ok(Some(doc)) = h_simp.await {
            h_lrclib.abort();
            return Some(doc);
        }
        h_lrclib.await.ok().flatten()
    }

    /// Translates `doc.lines` into `target_lang` using a zero-API-key HTTPS endpoint.
    /// Keeps original timestamps, blank instrumental gaps, and projects word progress.
    pub async fn translate(
        net: &NetworkClient,
        doc: &LyricsDocument,
        target_lang: &str,
    ) -> Result<TranslatedLyrics, CoreError> {
        let target = normalize_lang(target_lang);
        if target.is_empty() {
            return Err(CoreError::Network("Target language is empty.".into()));
        }

        let mut translatable_indices: Vec<usize> = Vec::with_capacity(doc.lines.len());
        let mut batches: Vec<Vec<&str>> = Vec::new();
        let mut current: Vec<&str> = Vec::with_capacity(32);
        let mut current_encoded_len = 0usize;

        for (i, line) in doc.lines.iter().enumerate() {
            let trimmed = line.text.trim();
            if trimmed.is_empty() {
                continue;
            }
            translatable_indices.push(i);
            let add_len = url_encoded_len(trimmed) + BATCH_DELIMITER_ENCODED_LEN;
            if !current.is_empty() && current_encoded_len + add_len > MAX_BATCH_ENCODED_BYTES {
                batches.push(std::mem::take(&mut current));
                current_encoded_len = 0;
            }
            current_encoded_len += add_len;
            current.push(trimmed);
        }
        if !current.is_empty() {
            batches.push(current);
        }

        if translatable_indices.is_empty() {
            return Ok(TranslatedLyrics {
                source_lang: "auto".into(),
                target_lang: target,
                already_in_target_lang: true,
                lines: doc.lines.clone(),
            });
        }

        let client = net.client();
        let mut translated_slots: Vec<String> = Vec::with_capacity(translatable_indices.len());
        let mut detected_source = String::from("auto");

        // Run batch 0 first to detect source language and early-exit if already in target language.
        let first_joined = batches[0].join(BATCH_DELIMITER);
        let (first_text, first_lang) =
            translate_google_web(&client, &first_joined, &target).await?;
        if !first_lang.is_empty() {
            detected_source = normalize_lang(&first_lang);
        }
        if detected_source == target {
            return Ok(TranslatedLyrics {
                source_lang: detected_source,
                target_lang: target,
                already_in_target_lang: true,
                lines: doc.lines.clone(),
            });
        }
        append_translated_batch(&first_text, batches[0].len(), &mut translated_slots)?;

        // Run remaining batches concurrently while preserving original batch ordering.
        if batches.len() > 1 {
            let mut join_set = tokio::task::JoinSet::new();
            for (batch_idx, batch) in batches.iter().enumerate().skip(1) {
                let c = client.clone();
                let joined = batch.join(BATCH_DELIMITER);
                let tgt = target.clone();
                let expected = batch.len();
                join_set.spawn(async move {
                    let (text, _lang) = translate_google_web(&c, &joined, &tgt).await?;
                    Ok::<(usize, usize, String), CoreError>((batch_idx, expected, text))
                });
            }
            let mut ordered: Vec<Option<(usize, String)>> = vec![None; batches.len() - 1];
            while let Some(res) = join_set.join_next().await {
                let (batch_idx, expected, text) =
                    res.map_err(|e| CoreError::Network(format!("Translation task failed: {e}")))??;
                ordered[batch_idx - 1] = Some((expected, text));
            }
            for item in ordered.into_iter().flatten() {
                append_translated_batch(&item.1, item.0, &mut translated_slots)?;
            }
        }

        // Build output in a single pass: move translated text without cloning translatable originals.
        let mut out_lines = Vec::with_capacity(doc.lines.len());
        let mut slot_iter = translatable_indices
            .into_iter()
            .zip(translated_slots)
            .peekable();

        for (line_idx, orig) in doc.lines.iter().enumerate() {
            if let Some(&(next_idx, _)) = slot_iter.peek()
                && next_idx == line_idx
                && let Some((_, new_text)) = slot_iter.next()
            {
                let words = if !orig.words.is_empty() {
                    project_word_timings(orig, &new_text)
                } else {
                    Vec::new()
                };
                out_lines.push(LyricLine {
                    time_ms: orig.time_ms,
                    end_ms: orig.end_ms,
                    text: new_text,
                    is_background: orig.is_background,
                    words,
                });
            } else {
                out_lines.push(orig.clone());
            }
        }

        Ok(TranslatedLyrics {
            source_lang: detected_source,
            target_lang: target,
            already_in_target_lang: false,
            lines: out_lines,
        })
    }
}

fn url_encoded_len(s: &str) -> usize {
    s.bytes()
        .map(|b| {
            if b.is_ascii_alphanumeric() || matches!(b, b'-' | b'_' | b'.' | b'~') {
                1
            } else {
                3
            }
        })
        .sum()
}

fn normalize_lang(tag: &str) -> String {
    let base = tag
        .trim()
        .split(['-', '_'])
        .next()
        .unwrap_or("")
        .to_lowercase();
    match base.as_str() {
        "iw" => "he".into(),
        "in" => "id".into(),
        _ => base,
    }
}

fn project_word_timings(orig: &LyricLine, translated: &str) -> Vec<LyricWord> {
    let start = orig
        .words
        .first()
        .map(|w| w.start_ms)
        .unwrap_or(orig.time_ms);
    let end = orig
        .words
        .last()
        .map(|w| w.end_ms)
        .or(orig.end_ms)
        .unwrap_or_else(|| start.saturating_add(2000));
    let span = end.saturating_sub(start).max(1);

    let tokens: Vec<(&str, u64)> = translated
        .split_whitespace()
        .map(|t| (t, t.chars().count().max(1) as u64))
        .collect();
    if tokens.is_empty() {
        return Vec::new();
    }
    let total_chars: u64 = tokens.iter().map(|&(_, w)| w).sum();
    let mut cursor = start;
    let mut out = Vec::with_capacity(tokens.len());

    for (i, &(token, weight)) in tokens.iter().enumerate() {
        let dur = if i + 1 == tokens.len() {
            end.saturating_sub(cursor)
        } else {
            span.saturating_mul(weight) / total_chars
        };
        let word_end = cursor.saturating_add(dur).min(end);
        out.push(LyricWord {
            text: token.to_string(),
            start_ms: cursor,
            end_ms: word_end,
        });
        cursor = word_end;
    }
    out
}

/// Parses standard `[mm:ss.xx] line` (including multi-timestamp `[t1][t2] line`) LRC text into sorted `LyricLine`s.
pub fn parse_lrc(lrc: &str) -> Vec<LyricLine> {
    let mut lines = Vec::with_capacity((lrc.len() / 32).max(16));
    let mut timestamps = Vec::with_capacity(2);
    for raw in lrc.lines() {
        let mut rest = raw.trim();
        timestamps.clear();
        while let Some(after_open) = rest.strip_prefix('[') {
            let Some(close) = after_open.find(']') else {
                break;
            };
            let tag = &after_open[..close];
            let Some(time_ms) = parse_lrc_timestamp(tag) else {
                break;
            };
            timestamps.push(time_ms);
            rest = &after_open[close + 1..];
        }
        if timestamps.is_empty() {
            continue;
        }
        let text = rest.trim();
        for &time_ms in &timestamps {
            lines.push(LyricLine {
                time_ms,
                end_ms: None,
                text: text.to_string(),
                is_background: false,
                words: Vec::new(),
            });
        }
    }
    lines.sort_by_key(|l| l.time_ms);
    for i in 0..lines.len().saturating_sub(1) {
        lines[i].end_ms = Some(lines[i + 1].time_ms);
    }
    lines
}

fn parse_lrc_timestamp(tag: &str) -> Option<u64> {
    let (mins_s, rest) = tag.split_once(':')?;
    let mins: u64 = mins_s.trim().parse().ok()?;
    let secs: f64 = rest.trim().parse().ok()?;
    if !secs.is_finite() || secs < 0.0 {
        return None;
    }
    let ms = (secs * 1000.0).round();
    if !ms.is_finite() || ms > u64::MAX as f64 {
        return None;
    }
    mins.checked_mul(60_000)?.checked_add(ms as u64)
}

async fn fetch_better_lyrics(client: &reqwest::Client, q: &LyricsQuery) -> Option<LyricsDocument> {
    let mut url = reqwest::Url::parse("https://lyrics-api.boidu.dev/getLyrics").ok()?;
    {
        let mut pairs = url.query_pairs_mut();
        pairs.append_pair("s", &q.title);
        pairs.append_pair("a", &q.artist);
        if let Some(d) = q.duration_secs {
            pairs.append_pair("d", &d.to_string());
        }
    }
    let resp = client
        .get(url)
        .timeout(Duration::from_secs(6))
        .send()
        .await
        .ok()?;
    if !resp.status().is_success() {
        return None;
    }
    let payload: BetterLyricsResponse = resp.json().await.ok()?;
    let ttml = payload.ttml.as_deref()?;
    let lines = parse_simple_ttml(ttml);
    if lines.is_empty() {
        return None;
    }
    let sync = if lines.iter().any(|l| !l.words.is_empty()) {
        "word"
    } else {
        "line"
    };
    Some(LyricsDocument {
        provider: "BetterLyrics".into(),
        sync_type: sync.into(),
        lines,
    })
}

async fn fetch_lrc_red(client: &reqwest::Client, q: &LyricsQuery) -> Option<LyricsDocument> {
    let search_query = format!("{} {}", q.title, q.artist).trim().to_string();
    if search_query.is_empty() {
        return None;
    }
    let mut url = reqwest::Url::parse("https://lrc.red/search.json").ok()?;
    url.query_pairs_mut().append_pair("q", &search_query);

    let resp = client
        .get(url)
        .timeout(Duration::from_secs(6))
        .send()
        .await
        .ok()?;
    if !resp.status().is_success() {
        return None;
    }
    let payload: LrcRedSearchResponse = resp.json().await.ok()?;
    let artists = [q.artist.as_str()];
    let hit = select_best_lrc_red_hit(&payload.hits, &q.title, &artists, q.duration_secs)?;
    let safe_isrc = sanitize_isrc(hit.isrc.as_deref()?)?;

    let ttml_url = format!("https://lrc.red/s/{safe_isrc}.ttml");
    let ttml_resp = client
        .get(ttml_url)
        .timeout(Duration::from_secs(6))
        .send()
        .await
        .ok()?;
    if !ttml_resp.status().is_success() {
        return None;
    }
    let ttml = ttml_resp.text().await.ok()?;
    let lines = parse_simple_ttml(&ttml);
    if lines.is_empty() {
        return None;
    }
    let sync = if lines.iter().any(|l| !l.words.is_empty()) {
        "word"
    } else {
        "line"
    };
    Some(LyricsDocument {
        provider: "lrc.red".into(),
        sync_type: sync.into(),
        lines,
    })
}

fn select_best_lrc_red_hit<'a>(
    hits: &'a [LrcRedHit],
    title: &str,
    artists: &[&str],
    duration_secs: Option<u32>,
) -> Option<&'a LrcRedHit> {
    let wanted_title = match_key(title);
    let wanted_artists: Vec<String> = artists
        .iter()
        .map(|a| match_key(a))
        .filter(|k| !k.is_empty())
        .collect();
    let target_dur = duration_secs.filter(|&d| d > 0).map(f64::from);

    let overlaps = |lhs: &str, rhs: &str| {
        !lhs.is_empty() && !rhs.is_empty() && (lhs.contains(rhs) || rhs.contains(lhs))
    };
    let hit_title =
        |hit: &LrcRedHit| match_key(hit.title.as_deref().or(hit.name.as_deref()).unwrap_or(""));
    let duration_gap = |hit: &LrcRedHit| -> Option<f64> {
        let hit_dur = hit
            .duration
            .filter(|d| d.is_finite() && *d > 0.0)
            .or_else(|| {
                hit.duration_ms
                    .filter(|ms| ms.is_finite() && *ms > 0.0)
                    .map(|ms| ms / 1000.0)
            })?;
        let wanted = target_dur?;
        Some((hit_dur - wanted).abs())
    };

    let same_artist = hits.iter().find(|hit| {
        let h_artist = match_key(hit.artist.as_deref().unwrap_or(""));
        overlaps(&hit_title(hit), &wanted_title)
            && duration_gap(hit).unwrap_or(0.0) <= 4.0
            && wanted_artists.iter().any(|wa| overlaps(&h_artist, wa))
    });
    // Artist names can differ by script or spelling, so an exact title and length also count.
    same_artist.or_else(|| {
        hits.iter().find(|hit| {
            let Some(gap) = duration_gap(hit) else {
                return false;
            };
            !wanted_title.is_empty() && hit_title(hit) == wanted_title && gap <= 2.0
        })
    })
}

fn match_key(text: &str) -> String {
    text.chars()
        .filter(|c| c.is_alphanumeric())
        .flat_map(char::to_lowercase)
        .collect()
}

fn sanitize_isrc(raw: &str) -> Option<String> {
    let cleaned: String = raw
        .chars()
        .filter(|c| c.is_ascii_alphanumeric())
        .take(16)
        .map(|c| c.to_ascii_uppercase())
        .collect();
    if cleaned.is_empty() {
        None
    } else {
        Some(cleaned)
    }
}

async fn fetch_simp_music(client: &reqwest::Client, q: &LyricsQuery) -> Option<LyricsDocument> {
    let track_id = q.track_id.trim();
    if track_id.is_empty() {
        return None;
    }
    let mut url = reqwest::Url::parse("https://api-lyrics.simpmusic.org/v1/").ok()?;
    url.path_segments_mut().ok()?.push(track_id);
    let resp = client
        .get(url)
        .timeout(Duration::from_secs(6))
        .send()
        .await
        .ok()?;
    if !resp.status().is_success() {
        return None;
    }
    let payload: SimpMusicResponse = resp.json().await.ok()?;
    let first = payload.data?.into_iter().next()?;
    let synced = first.synced_lyrics.as_deref()?;
    let lines = parse_lrc(synced);
    if lines.is_empty() {
        return None;
    }
    Some(LyricsDocument {
        provider: "SimpMusic".into(),
        sync_type: "line".into(),
        lines,
    })
}

async fn fetch_lrclib(client: &reqwest::Client, q: &LyricsQuery) -> Option<LyricsDocument> {
    let mut url = reqwest::Url::parse("https://lrclib.net/api/get").ok()?;
    {
        let mut pairs = url.query_pairs_mut();
        pairs.append_pair("track_name", &q.title);
        pairs.append_pair("artist_name", &q.artist);
        if let Some(album) = q.album.as_deref().filter(|s| !s.is_empty()) {
            pairs.append_pair("album_name", album);
        }
        if let Some(d) = q.duration_secs {
            pairs.append_pair("duration", &d.to_string());
        }
    }
    let resp = client
        .get(url)
        .timeout(Duration::from_secs(6))
        .send()
        .await
        .ok()?;
    if !resp.status().is_success() {
        return None;
    }
    let payload: LrclibResponse = resp.json().await.ok()?;
    if let Some(synced) = payload.synced_lyrics.as_deref() {
        let lines = parse_lrc(synced);
        if !lines.is_empty() {
            return Some(LyricsDocument {
                provider: "LRCLIB".into(),
                sync_type: "line".into(),
                lines,
            });
        }
    }
    if let Some(plain) = payload.plain_lyrics.as_deref() {
        let lines: Vec<LyricLine> = plain
            .lines()
            .map(|l| LyricLine {
                time_ms: 0,
                end_ms: None,
                text: l.to_string(),
                is_background: false,
                words: Vec::new(),
            })
            .collect();
        if !lines.is_empty() {
            return Some(LyricsDocument {
                provider: "LRCLIB".into(),
                sync_type: "plain".into(),
                lines,
            });
        }
    }
    None
}

async fn translate_google_web(
    client: &reqwest::Client,
    text: &str,
    target_lang: &str,
) -> Result<(String, String), CoreError> {
    let mut url = reqwest::Url::parse("https://translate.googleapis.com/translate_a/single")
        .map_err(|e| CoreError::Network(e.to_string()))?;
    {
        let mut pairs = url.query_pairs_mut();
        pairs.append_pair("client", "gtx");
        pairs.append_pair("sl", "auto");
        pairs.append_pair("tl", target_lang);
        pairs.append_pair("dt", "t");
        pairs.append_pair("q", text);
    }

    let resp = client
        .get(url)
        .timeout(Duration::from_secs(12))
        .send()
        .await
        .map_err(|e| CoreError::Network(format!("Translation request failed: {e}")))?;
    if !resp.status().is_success() {
        return Err(CoreError::Network(format!(
            "Translation returned HTTP {}",
            resp.status()
        )));
    }
    let body: serde_json::Value = resp
        .json()
        .await
        .map_err(|e| CoreError::Network(format!("Invalid translation JSON: {e}")))?;

    let mut out = String::with_capacity(text.len());
    if let Some(segments) = body.get(0).and_then(|v| v.as_array()) {
        for seg in segments {
            if let Some(chunk) = seg.get(0).and_then(|v| v.as_str()) {
                out.push_str(chunk);
            }
        }
    }
    let source_lang = body
        .get(2)
        .and_then(|v| v.as_str())
        .unwrap_or("auto")
        .to_string();

    Ok((out, source_lang))
}

const MAX_TTML_BYTES: usize = 2 * 1024 * 1024;
const MAX_TTML_SPAN_DEPTH: usize = 32;

/// TTML line extractor handling `<p begin="..." end="...">`, nested `<span>` timed words,
/// background vocals (`ttm:role="x-bg"`), and skipping `x-translation` / `x-roman` spans.
pub fn parse_simple_ttml(ttml: &str) -> Vec<LyricLine> {
    if ttml.len() > MAX_TTML_BYTES {
        return Vec::new();
    }
    let mut out = Vec::new();
    let mut rest = ttml;
    while let Some(p_start) = find_opening_tag(rest, "<p") {
        rest = &rest[p_start + 2..];
        let Some(tag_end) = rest.find('>') else {
            break;
        };
        let attrs = &rest[..tag_end];
        rest = &rest[tag_end + 1..];
        if attrs.trim_end().ends_with('/') {
            continue;
        }
        let Some(close_idx) = rest.find("</p>") else {
            break;
        };
        let inner = &rest[..close_idx];
        rest = &rest[close_idx + 4..];

        let p_role = parse_ttml_role(attrs, SpanRole::Main);
        if p_role == SpanRole::Skipped {
            continue;
        }
        let begin_ms = extract_attr(attrs, "begin")
            .and_then(parse_ttml_time)
            .unwrap_or(0);
        let end_ms = extract_attr(attrs, "end").and_then(parse_ttml_time);

        parse_ttml_paragraph(
            inner,
            begin_ms,
            end_ms,
            p_role == SpanRole::Background,
            &mut out,
        );
    }
    out
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum SpanRole {
    Main,
    Background,
    Skipped,
}

struct SpanFrame {
    role: SpanRole,
    start_ms: Option<u64>,
    end_ms: Option<u64>,
    text: String,
    is_bg_root: bool,
}

struct BgGroup {
    start_ms: Option<u64>,
    end_ms: Option<u64>,
    text: String,
    words: Vec<LyricWord>,
}

fn parse_ttml_role(attrs: &str, inherited: SpanRole) -> SpanRole {
    match extract_attr_with_suffix(attrs, "role") {
        Some("x-translation" | "x-roman") => SpanRole::Skipped,
        Some("x-bg") => {
            if inherited == SpanRole::Skipped {
                SpanRole::Skipped
            } else {
                SpanRole::Background
            }
        }
        _ => inherited,
    }
}

fn parse_ttml_paragraph(
    inner: &str,
    p_begin_ms: u64,
    p_end_ms: Option<u64>,
    p_is_background: bool,
    out: &mut Vec<LyricLine>,
) {
    let mut main_text = String::new();
    let mut main_words: Vec<LyricWord> = Vec::new();
    let mut bg_groups: Vec<BgGroup> = Vec::new();
    let mut active_bg: Option<BgGroup> = None;
    let mut stack: Vec<SpanFrame> = Vec::new();

    if p_is_background {
        active_bg = Some(BgGroup {
            start_ms: Some(p_begin_ms),
            end_ms: p_end_ms,
            text: String::new(),
            words: Vec::new(),
        });
    }

    let base_role = if p_is_background {
        SpanRole::Background
    } else {
        SpanRole::Main
    };

    let mut pos = 0;
    while pos < inner.len() {
        let Some(rel_lt) = inner[pos..].find('<') else {
            let chunk = decode_xml_entities(&inner[pos..]);
            push_ttml_text(
                &chunk,
                base_role,
                &mut stack,
                &mut main_text,
                &mut active_bg,
            );
            break;
        };
        if rel_lt > 0 {
            let chunk = decode_xml_entities(&inner[pos..pos + rel_lt]);
            push_ttml_text(
                &chunk,
                base_role,
                &mut stack,
                &mut main_text,
                &mut active_bg,
            );
        }
        let tag_start = pos + rel_lt + 1;
        let Some(rel_gt) = inner[tag_start..].find('>') else {
            break;
        };
        let raw_tag = inner[tag_start..tag_start + rel_gt].trim();
        pos = tag_start + rel_gt + 1;

        if raw_tag.is_empty() || raw_tag.starts_with('!') || raw_tag.starts_with('?') {
            continue;
        }
        if let Some(closing) = raw_tag.strip_prefix('/') {
            let tag_name = closing.trim();
            if tag_name.eq_ignore_ascii_case("span")
                && let Some(frame) = stack.pop()
            {
                match frame.role {
                    SpanRole::Skipped => {}
                    SpanRole::Main => {
                        if let (Some(s), Some(e)) = (frame.start_ms, frame.end_ms) {
                            let word = normalize_whitespace(&frame.text);
                            if !word.is_empty() {
                                main_words.push(LyricWord {
                                    text: word,
                                    start_ms: s,
                                    end_ms: e.max(s),
                                });
                            }
                        }
                    }
                    SpanRole::Background => {
                        if let (Some(s), Some(e)) = (frame.start_ms, frame.end_ms)
                            && !frame.is_bg_root
                            && let Some(ref mut bg) = active_bg
                        {
                            let word = normalize_whitespace(&frame.text);
                            if !word.is_empty() {
                                bg.words.push(LyricWord {
                                    text: word,
                                    start_ms: s,
                                    end_ms: e.max(s),
                                });
                            }
                        }
                        if frame.is_bg_root
                            && let Some(bg) = active_bg.take()
                        {
                            bg_groups.push(bg);
                        }
                    }
                }
            }
            continue;
        }

        let self_closing = raw_tag.ends_with('/');
        let tag_body = raw_tag.strip_suffix('/').unwrap_or(raw_tag).trim_end();
        let name_end = tag_body
            .find(|c: char| c.is_ascii_whitespace())
            .unwrap_or(tag_body.len());
        let tag_name = &tag_body[..name_end];
        let attrs = &tag_body[name_end..];

        if tag_name.eq_ignore_ascii_case("br") {
            push_ttml_text(" ", base_role, &mut stack, &mut main_text, &mut active_bg);
        } else if tag_name.eq_ignore_ascii_case("span")
            && !self_closing
            && stack.len() < MAX_TTML_SPAN_DEPTH
        {
            let inherited = stack.last().map(|f| f.role).unwrap_or(base_role);
            let role = parse_ttml_role(attrs, inherited);
            let start_ms = extract_attr(attrs, "begin").and_then(parse_ttml_time);
            let end_ms = extract_attr(attrs, "end").and_then(parse_ttml_time);
            let is_bg_root = role == SpanRole::Background && inherited != SpanRole::Background;
            if is_bg_root {
                active_bg = Some(BgGroup {
                    start_ms,
                    end_ms,
                    text: String::new(),
                    words: Vec::new(),
                });
            }
            stack.push(SpanFrame {
                role,
                start_ms,
                end_ms,
                text: String::new(),
                is_bg_root,
            });
        }
    }

    if let Some(bg) = active_bg.take() {
        bg_groups.push(bg);
    }

    let cleaned_main = normalize_whitespace(&main_text);
    if !cleaned_main.is_empty() {
        out.push(LyricLine {
            time_ms: p_begin_ms,
            end_ms: p_end_ms,
            text: cleaned_main,
            is_background: false,
            words: main_words,
        });
    }

    for bg in bg_groups {
        let cleaned_bg = normalize_whitespace(&bg.text);
        if cleaned_bg.is_empty() {
            continue;
        }
        let time_ms = bg
            .start_ms
            .or_else(|| bg.words.first().map(|w| w.start_ms))
            .unwrap_or(p_begin_ms);
        let end_ms = bg
            .end_ms
            .or_else(|| bg.words.last().map(|w| w.end_ms))
            .or(p_end_ms);
        out.push(LyricLine {
            time_ms,
            end_ms,
            text: cleaned_bg,
            is_background: true,
            words: bg.words,
        });
    }
}

fn push_ttml_text(
    chunk: &str,
    base_role: SpanRole,
    stack: &mut [SpanFrame],
    main_text: &mut String,
    active_bg: &mut Option<BgGroup>,
) {
    let role = stack.last().map(|f| f.role).unwrap_or(base_role);
    match role {
        SpanRole::Skipped => {}
        SpanRole::Main => {
            main_text.push_str(chunk);
            if let Some(frame) = stack.last_mut() {
                frame.text.push_str(chunk);
            }
        }
        SpanRole::Background => {
            if let Some(bg) = active_bg.as_mut() {
                bg.text.push_str(chunk);
            }
            if let Some(frame) = stack.last_mut() {
                frame.text.push_str(chunk);
            }
        }
    }
}

fn normalize_whitespace(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    let mut pending_space = false;
    for ch in s.chars() {
        if ch.is_whitespace() {
            if !out.is_empty() {
                pending_space = true;
            }
        } else {
            if pending_space {
                out.push(' ');
                pending_space = false;
            }
            out.push(ch);
        }
    }
    out
}

fn find_opening_tag(haystack: &str, prefix: &str) -> Option<usize> {
    let mut offset = 0;
    while let Some(idx) = haystack[offset..].find(prefix) {
        let abs = offset + idx;
        let next = haystack.as_bytes().get(abs + prefix.len()).copied();
        if matches!(next, Some(b' ' | b'\t' | b'\n' | b'\r' | b'>' | b'/')) {
            return Some(abs);
        }
        offset = abs + prefix.len();
    }
    None
}

/// Extracts an XML attribute value matching exact `name` or any namespaced `<ns>:<name>`.
fn extract_attr_with_suffix<'a>(attrs: &'a str, name: &str) -> Option<&'a str> {
    if let Some(val) = extract_attr(attrs, name) {
        return Some(val);
    }
    let bytes = attrs.as_bytes();
    let mut offset = 0;
    while let Some(rel) = attrs[offset..].find(':') {
        let colon = offset + rel;
        let after_colon = colon + 1;
        if attrs[after_colon..].starts_with(name) {
            let after_name = after_colon + name.len();
            if attrs[after_name..].starts_with("=\"") {
                let mut prefix_start = colon;
                while prefix_start > 0 && !bytes[prefix_start - 1].is_ascii_whitespace() {
                    prefix_start -= 1;
                }
                if prefix_start < colon {
                    let val_start = after_name + 2;
                    let val_end = attrs[val_start..].find('"')?;
                    return Some(&attrs[val_start..val_start + val_end]);
                }
            }
        }
        offset = after_colon;
    }
    None
}

/// Extracts an XML attribute value by exact attribute name (requiring a whitespace/start boundary) with zero allocation.
fn extract_attr<'a>(attrs: &'a str, name: &str) -> Option<&'a str> {
    let bytes = attrs.as_bytes();
    let mut offset = 0;
    while let Some(rel) = attrs[offset..].find(name) {
        let idx = offset + rel;
        let valid_before = idx == 0 || bytes[idx - 1].is_ascii_whitespace();
        let after = idx + name.len();
        if valid_before && attrs[after..].starts_with("=\"") {
            let val_start = after + 2;
            let val_end = attrs[val_start..].find('"')?;
            return Some(&attrs[val_start..val_start + val_end]);
        }
        offset = after;
    }
    None
}

fn parse_ttml_time(s: &str) -> Option<u64> {
    let trimmed = s.trim();
    if let Some(ms_str) = trimmed.strip_suffix("ms") {
        let ms: f64 = ms_str.trim().parse().ok()?;
        return finite_nonneg_to_u64(ms.round());
    }
    let clean = trimmed.strip_suffix('s').unwrap_or(trimmed).trim();
    let mut parts = clean.split(':');
    let first = parts.next()?;
    match (parts.next(), parts.next(), parts.next()) {
        (None, _, _) => {
            let secs: f64 = first.parse().ok()?;
            finite_nonneg_to_u64((secs * 1000.0).round())
        }
        (Some(sec), None, _) => {
            let mins = first.parse::<u64>().ok()?;
            let secs: f64 = sec.parse().ok()?;
            let sec_ms = finite_nonneg_to_u64((secs * 1000.0).round())?;
            mins.checked_mul(60_000)?.checked_add(sec_ms)
        }
        (Some(m), Some(sec), None) => {
            let hrs = first.parse::<u64>().ok()?;
            let mins = m.parse::<u64>().ok()?;
            let secs: f64 = sec.parse().ok()?;
            let sec_ms = finite_nonneg_to_u64((secs * 1000.0).round())?;
            hrs.checked_mul(3_600_000)?
                .checked_add(mins.checked_mul(60_000)?)?
                .checked_add(sec_ms)
        }
        _ => None,
    }
}

fn finite_nonneg_to_u64(v: f64) -> Option<u64> {
    if v.is_finite() && v >= 0.0 && v <= u64::MAX as f64 {
        Some(v as u64)
    } else {
        None
    }
}

fn append_translated_batch(
    translated_text: &str,
    expected_len: usize,
    slots: &mut Vec<String>,
) -> Result<(), CoreError> {
    let start_len = slots.len();
    for part in translated_text.split('\u{E000}') {
        slots.push(part.trim().to_string());
    }
    if slots.len() - start_len != expected_len {
        slots.truncate(start_len);
        return Err(CoreError::Network(
            "Translation response line count mismatch.".into(),
        ));
    }
    Ok(())
}

/// Decodes standard XML entities in a single pass with zero allocation when no `&` is present.
fn decode_xml_entities(input: &str) -> std::borrow::Cow<'_, str> {
    let bytes = input.as_bytes();
    if !bytes.contains(&b'&') {
        return std::borrow::Cow::Borrowed(input);
    }

    let mut out = String::with_capacity(input.len());
    let mut i = 0;
    let len = input.len();
    while i < len {
        if bytes[i] == b'&' {
            let rest = &input[i..];
            if let Some(semi) = rest.find(';') {
                let entity = &rest[1..semi];
                let decoded = match entity {
                    "amp" => Some('&'),
                    "lt" => Some('<'),
                    "gt" => Some('>'),
                    "quot" => Some('"'),
                    "apos" | "#39" | "#x27" | "#X27" => Some('\''),
                    _ => None,
                };
                if let Some(ch) = decoded {
                    out.push(ch);
                    i += semi + 1;
                    continue;
                }
            }
            out.push('&');
            i += 1;
        } else {
            let next_amp = input[i..].find('&').map(|rel| i + rel).unwrap_or(len);
            out.push_str(&input[i..next_amp]);
            i = next_amp;
        }
    }
    std::borrow::Cow::Owned(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_lrc_timestamps_and_end_times() {
        let lrc = "[00:01.50]First line\n[00:05.00]Second line\n[00:10.25]";
        let lines = parse_lrc(lrc);
        assert_eq!(lines.len(), 3);
        assert_eq!(lines[0].time_ms, 1500);
        assert_eq!(lines[0].end_ms, Some(5000));
        assert_eq!(lines[0].text, "First line");
        assert_eq!(lines[2].text, "");
    }

    #[test]
    fn parses_multi_timestamp_lrc_and_rejects_invalid_timestamps() {
        let lrc = "[00:02.00][00:20.50]Chorus\n[00:-1.0]Bad\n[00:NaN]Bad2\n[00:10.00]Verse";
        let lines = parse_lrc(lrc);
        assert_eq!(lines.len(), 3);
        assert_eq!(lines[0].time_ms, 2_000);
        assert_eq!(lines[0].text, "Chorus");
        assert_eq!(lines[1].time_ms, 10_000);
        assert_eq!(lines[1].text, "Verse");
        assert_eq!(lines[2].time_ms, 20_500);
        assert_eq!(lines[2].text, "Chorus");
    }

    #[test]
    fn normalizes_legacy_language_aliases() {
        assert_eq!(normalize_lang("iw-IL"), "he");
        assert_eq!(normalize_lang("in_ID"), "id");
        assert_eq!(normalize_lang("th-TH"), "th");
    }

    #[test]
    fn projects_word_timings_onto_translated_text() {
        let orig = LyricLine {
            time_ms: 1000,
            end_ms: Some(5000),
            text: "hello world".into(),
            is_background: false,
            words: vec![
                LyricWord {
                    text: "hello".into(),
                    start_ms: 1000,
                    end_ms: 3000,
                },
                LyricWord {
                    text: "world".into(),
                    start_ms: 3000,
                    end_ms: 5000,
                },
            ],
        };
        let projected = project_word_timings(&orig, "bonjour le monde");
        assert_eq!(projected.len(), 3);
        assert_eq!(projected.first().unwrap().start_ms, 1000);
        assert_eq!(projected.last().unwrap().end_ms, 5000);
    }

    #[test]
    fn parses_simple_ttml() {
        let ttml = r#"<tt><body><div><p begin="00:02.000" end="00:04.500"><span>Hello</span> world</p></div></body></tt>"#;
        let lines = parse_simple_ttml(ttml);
        assert_eq!(lines.len(), 1);
        assert_eq!(lines[0].time_ms, 2000);
        assert_eq!(lines[0].end_ms, Some(4500));
        assert_eq!(lines[0].text, "Hello world");
        assert!(lines[0].words.is_empty());
    }

    #[test]
    fn parses_ttml_entities_self_closing_and_word_spans() {
        let ttml = r#"<tt><body><div><p begin="1.0s"/><p suspend="99s" begin="2.5s" end="5000ms"><span begin="2.5s" end="3.5s">I&apos;m</span> <span begin="3.5s" end="5.0s">rock &amp; roll</span></p></div></body></tt>"#;
        let lines = parse_simple_ttml(ttml);
        assert_eq!(lines.len(), 1);
        assert_eq!(lines[0].time_ms, 2500);
        assert_eq!(lines[0].end_ms, Some(5000));
        assert_eq!(lines[0].text, "I'm rock & roll");
        assert_eq!(lines[0].words.len(), 2);
        assert_eq!(lines[0].words[0].text, "I'm");
        assert_eq!(lines[0].words[1].text, "rock & roll");
    }

    #[test]
    fn parses_ttml_background_and_skips_translation_and_roman() {
        let ttml = r#"
            <tt><body><div>
              <p begin="10s" end="14s">
                <span begin="10s" end="11s">Hello</span>
                <span begin="11s" end="12s">world</span>
                <span ttm:role="x-bg" begin="12s" end="14s">
                  <span begin="12s" end="13s">ooh</span>
                  <span begin="13s" end="14s">yeah</span>
                  <span ttm:role="x-translation">nested skip</span>
                </span>
                <span ttm:role="x-translation">Bonjour <span>le monde</span></span>
                <span ttm:role="x-roman">he-lo werld</span>
              </p>
            </div></body></tt>
        "#;
        let lines = parse_simple_ttml(ttml);
        assert_eq!(lines.len(), 2);

        assert!(!lines[0].is_background);
        assert_eq!(lines[0].time_ms, 10_000);
        assert_eq!(lines[0].end_ms, Some(14_000));
        assert_eq!(lines[0].text, "Hello world");
        assert_eq!(lines[0].words.len(), 2);
        assert_eq!(lines[0].words[0].text, "Hello");
        assert_eq!(lines[0].words[1].text, "world");

        assert!(lines[1].is_background);
        assert_eq!(lines[1].time_ms, 12_000);
        assert_eq!(lines[1].end_ms, Some(14_000));
        assert_eq!(lines[1].text, "ooh yeah");
        assert_eq!(lines[1].words.len(), 2);
        assert_eq!(lines[1].words[0].text, "ooh");
        assert_eq!(lines[1].words[1].text, "yeah");
    }

    #[test]
    fn parses_unprefixed_bg_role_without_span_timestamps() {
        let ttml = r#"<tt><body><div><p begin="1.0s" end="4.0s">Main <span role="x-bg">(echo)</span></p></div></body></tt>"#;
        let lines = parse_simple_ttml(ttml);
        assert_eq!(lines.len(), 2);
        assert_eq!(lines[0].text, "Main");
        assert!(!lines[0].is_background);
        assert_eq!(lines[1].text, "(echo)");
        assert!(lines[1].is_background);
        assert_eq!(lines[1].time_ms, 1_000);
        assert_eq!(lines[1].end_ms, Some(4_000));
    }

    #[test]
    fn selects_best_lrc_red_hit_and_sanitizes_isrc() {
        let payload = serde_json::json!({
            "hits": [
                {
                    "title": "Nude",
                    "artist": "Cover Band",
                    "duration": 255.0,
                    "isrc": "US-COV-00-00001"
                },
                {
                    "title": "Nude",
                    "artist": "Radiohead",
                    "durationMs": 255_000,
                    "isrc": "gb-bks-07-00525"
                }
            ]
        });
        let resp: LrcRedSearchResponse = serde_json::from_value(payload).unwrap();
        let hit = select_best_lrc_red_hit(&resp.hits, "Nude", &["Radiohead"], Some(256)).unwrap();
        assert_eq!(
            sanitize_isrc(hit.isrc.as_deref().unwrap()).as_deref(),
            Some("GBBKS0700525")
        );

        // Exact title + duration <= 2s fallback when artist spelling differs.
        let fallback = select_best_lrc_red_hit(&resp.hits, "Nude", &["レディオヘッド"], Some(256));
        assert!(fallback.is_some());

        // No match when title and duration don't match.
        let none =
            select_best_lrc_red_hit(&resp.hits, "Completely Different", &["Nobody"], Some(120));
        assert!(none.is_none());

        assert_eq!(sanitize_isrc("../../bad"), Some("BAD".into()));
        assert_eq!(sanitize_isrc("---"), None);
        assert_eq!(
            sanitize_isrc("ABCDEFGHIJKLMNOPQRSTUVWXYZ").unwrap().len(),
            16
        );
    }

    #[test]
    fn rejects_oversized_ttml_and_caps_span_nesting() {
        let oversized = "x".repeat(MAX_TTML_BYTES + 1);
        assert!(parse_simple_ttml(&oversized).is_empty());

        let open = "<span>".repeat(64);
        let close = "</span>".repeat(64);
        let nested = format!("<p begin=\"0s\" end=\"2s\">{open}hello{close}</p>");
        let lines = parse_simple_ttml(&nested);
        assert_eq!(lines.len(), 1);
    }
}
