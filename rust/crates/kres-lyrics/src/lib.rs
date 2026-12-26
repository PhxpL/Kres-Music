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
struct LrcRedResponse {
    synced: Option<String>,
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
        let (first_text, first_lang) = translate_google_web(&client, &first_joined, &target).await?;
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
                let (batch_idx, expected, text) = res
                    .map_err(|e| CoreError::Network(format!("Translation task failed: {e}")))??;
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
    let start = orig.words.first().map(|w| w.start_ms).unwrap_or(orig.time_ms);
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
    let mut url = reqwest::Url::parse("https://lrc.red/api/lyrics").ok()?;
    {
        let mut pairs = url.query_pairs_mut();
        pairs.append_pair("track", &q.title);
        pairs.append_pair("artist", &q.artist);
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
    let payload: LrcRedResponse = resp.json().await.ok()?;
    let lrc = payload.synced.as_deref()?;
    let lines = parse_lrc(lrc);
    if lines.is_empty() {
        return None;
    }
    Some(LyricsDocument {
        provider: "lrc.red".into(),
        sync_type: "line".into(),
        lines,
    })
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

/// Minimal TTML line extractor (extracts `<p begin="..." end="...">...</p>` and timed `<span begin="..." end="...">` words).
pub fn parse_simple_ttml(ttml: &str) -> Vec<LyricLine> {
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

        let begin_ms = extract_attr(attrs, "begin")
            .and_then(parse_ttml_time)
            .unwrap_or(0);
        let end_ms = extract_attr(attrs, "end").and_then(parse_ttml_time);
        let text = extract_xml_text(inner);
        if text.is_empty() {
            continue;
        }
        let words = parse_ttml_words(inner);
        out.push(LyricLine {
            time_ms: begin_ms,
            end_ms,
            text,
            is_background: false,
            words,
        });
    }
    out
}

fn find_opening_tag(haystack: &str, prefix: &str) -> Option<usize> {
    let mut offset = 0;
    while let Some(idx) = haystack[offset..].find(prefix) {
        let abs = offset + idx;
        let next = haystack.as_bytes().get(abs + prefix.len()).copied();
        if matches!(next, Some(b' ' | b'\t' | b'\n' | b'\r' | b'>')) {
            return Some(abs);
        }
        offset = abs + prefix.len();
    }
    None
}

fn parse_ttml_words(inner: &str) -> Vec<LyricWord> {
    let mut words = Vec::new();
    let mut rest = inner;
    while let Some(span_start) = find_opening_tag(rest, "<span") {
        rest = &rest[span_start + 5..];
        let Some(tag_end) = rest.find('>') else {
            break;
        };
        let attrs = &rest[..tag_end];
        rest = &rest[tag_end + 1..];
        if attrs.trim_end().ends_with('/') {
            continue;
        }
        let Some(close_idx) = rest.find("</span>") else {
            break;
        };
        let body = &rest[..close_idx];
        rest = &rest[close_idx + 7..];

        if let (Some(start_ms), Some(end_ms)) = (
            extract_attr(attrs, "begin").and_then(parse_ttml_time),
            extract_attr(attrs, "end").and_then(parse_ttml_time),
        ) {
            let word_text = extract_xml_text(body);
            if !word_text.is_empty() {
                words.push(LyricWord {
                    text: word_text,
                    start_ms,
                    end_ms: end_ms.max(start_ms),
                });
            }
        }
    }
    words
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

/// Strips XML tags, decodes standard XML entities, and trims whitespace in a single pass.
fn extract_xml_text(input: &str) -> String {
    let bytes = input.as_bytes();
    let has_tag = bytes.contains(&b'<');
    let has_amp = bytes.contains(&b'&');
    if !has_tag && !has_amp {
        return input.trim().to_string();
    }

    let mut out = String::with_capacity(if has_tag { input.len() / 2 } else { input.len() });
    let mut i = 0;
    let len = input.len();
    while i < len {
        let b = bytes[i];
        if b == b'<' {
            match input[i + 1..].find('>') {
                Some(rel) => i += rel + 2,
                None => break,
            }
        } else if b == b'&' {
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
            let next_special = input[i..]
                .find(['<', '&'])
                .map(|rel| i + rel)
                .unwrap_or(len);
            out.push_str(&input[i..next_special]);
            i = next_special;
        }
    }

    let trimmed = out.trim();
    if trimmed.len() == out.len() {
        out
    } else {
        let start = trimmed.as_ptr() as usize - out.as_ptr() as usize;
        let end = start + trimmed.len();
        out.truncate(end);
        if start > 0 {
            out.drain(..start);
        }
        out
    }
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
                LyricWord { text: "hello".into(), start_ms: 1000, end_ms: 3000 },
                LyricWord { text: "world".into(), start_ms: 3000, end_ms: 5000 },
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
}
