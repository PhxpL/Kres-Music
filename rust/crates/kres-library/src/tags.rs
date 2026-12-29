use lofty::config::ParseOptions;
use lofty::file::{AudioFile, TaggedFileExt};
use lofty::prelude::{Accessor, ItemKey};
use lofty::probe::Probe;
use std::path::Path;

/// Maximum embedded cover art payload size kept in memory (10 MB).
pub const MAX_COVER_BYTES: usize = 10 * 1024 * 1024;
const MAX_ABS_REPLAY_GAIN_DB: f32 = 60.0;
const MAX_REPLAY_GAIN_PEAK: f32 = 10.0;

/// Parsed audio metadata extracted from a local file via `lofty` (`MIT OR Apache-2.0`).
#[derive(Debug, Clone, PartialEq)]
pub struct AudioTags {
    pub title: Option<String>,
    pub artist: Option<String>,
    pub album: Option<String>,
    pub duration_secs: f64,
    pub replay_gain_track_db: Option<f32>,
    pub replay_gain_track_peak: Option<f32>,
    pub cover_mime: Option<String>,
    pub cover_bytes: Option<Vec<u8>>,
}

/// Reads metadata, ReplayGain tags, and the first embedded cover art picture from `path`.
/// Returns `None` if the file cannot be opened or recognized as a supported audio container.
pub fn read_audio_tags(path: &Path) -> Option<AudioTags> {
    read_audio_tags_inner(path, true)
}

/// Reads basic metadata (`title`, `artist`, `album`, `duration_secs`) without reading
/// embedded cover art from disk or parsing ReplayGain tags.
pub fn read_basic_tags(path: &Path) -> Option<AudioTags> {
    read_audio_tags_inner(path, false)
}

fn read_audio_tags_inner(path: &Path, include_extras: bool) -> Option<AudioTags> {
    let probe = Probe::open(path).ok()?;
    let tagged = if include_extras {
        probe.read().ok()?
    } else {
        probe
            .options(ParseOptions::new().read_cover_art(false))
            .read()
            .ok()?
    };
    let duration_secs = tagged.properties().duration().as_secs_f64();
    let tag = tagged.primary_tag().or_else(|| tagged.first_tag());

    let (title, artist, album, replay_gain_track_db, replay_gain_track_peak, cover_mime, cover_bytes) =
        if let Some(tag) = tag {
            let (rg_db, rg_peak, mime, bytes) = if include_extras {
                let rg_db = tag
                    .get_string(&ItemKey::ReplayGainTrackGain)
                    .and_then(parse_replay_gain_db);
                let rg_peak = tag
                    .get_string(&ItemKey::ReplayGainTrackPeak)
                    .and_then(|s| s.trim().parse::<f32>().ok())
                    .filter(|v| v.is_finite() && *v >= 0.0 && *v <= MAX_REPLAY_GAIN_PEAK);
                let (mime, bytes) = tag
                    .pictures()
                    .iter()
                    .find(|pic| pic.data().len() <= MAX_COVER_BYTES)
                    .map(|pic| {
                        let mime = pic.mime_type().map(|m| m.as_str().to_string());
                        (mime, Some(pic.data().to_vec()))
                    })
                    .unwrap_or((None, None));
                (rg_db, rg_peak, mime, bytes)
            } else {
                (None, None, None, None)
            };
            (
                tag.title().map(|s| s.into_owned()),
                tag.artist().map(|s| s.into_owned()),
                tag.album().map(|s| s.into_owned()),
                rg_db,
                rg_peak,
                mime,
                bytes,
            )
        } else {
            (None, None, None, None, None, None, None)
        };

    Some(AudioTags {
        title,
        artist,
        album,
        duration_secs,
        replay_gain_track_db,
        replay_gain_track_peak,
        cover_mime,
        cover_bytes,
    })
}

/// Parses ReplayGain strings such as `"-6.42 dB"` or `"+1.5"` into decibels.
pub fn parse_replay_gain_db(raw: &str) -> Option<f32> {
    let trimmed = raw
        .trim()
        .trim_end_matches("dB")
        .trim_end_matches("db")
        .trim();
    trimmed
        .parse::<f32>()
        .ok()
        .filter(|v| v.is_finite() && v.abs() <= MAX_ABS_REPLAY_GAIN_DB)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_replay_gain_values() {
        assert_eq!(parse_replay_gain_db("-6.42 dB"), Some(-6.42));
        assert_eq!(parse_replay_gain_db("+1.5 db"), Some(1.5));
        assert_eq!(parse_replay_gain_db("0.0"), Some(0.0));
        assert_eq!(parse_replay_gain_db("not-a-number"), None);
        assert_eq!(parse_replay_gain_db("NaN"), None);
        assert_eq!(parse_replay_gain_db("inf"), None);
        assert_eq!(parse_replay_gain_db("-999.0 dB"), None);
    }

    #[test]
    fn missing_file_returns_none() {
        let missing = Path::new("/nonexistent/kresmusic-test-track.flac");
        assert!(read_audio_tags(missing).is_none());
        assert!(read_basic_tags(missing).is_none());
    }
}
