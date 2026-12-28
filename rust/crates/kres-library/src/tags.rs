use lofty::file::{AudioFile, TaggedFileExt};
use lofty::prelude::{Accessor, ItemKey};
use lofty::read_from_path;
use std::path::Path;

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
    let tagged = read_from_path(path).ok()?;
    let duration_secs = tagged.properties().duration().as_secs_f64();
    let tag = tagged.primary_tag().or_else(|| tagged.first_tag());

    let (title, artist, album, replay_gain_track_db, replay_gain_track_peak, cover_mime, cover_bytes) =
        if let Some(tag) = tag {
            let rg_db = tag
                .get_string(&ItemKey::ReplayGainTrackGain)
                .and_then(parse_replay_gain_db);
            let rg_peak = tag
                .get_string(&ItemKey::ReplayGainTrackPeak)
                .and_then(|s| s.trim().parse::<f32>().ok());
            let (mime, bytes) = tag
                .pictures()
                .first()
                .map(|pic| {
                    let mime = pic.mime_type().map(|m| m.as_str().to_string());
                    (mime, Some(pic.data().to_vec()))
                })
                .unwrap_or((None, None));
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
    trimmed.parse::<f32>().ok().filter(|v| v.is_finite())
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
    }

    #[test]
    fn missing_file_returns_none() {
        assert!(read_audio_tags(Path::new("/nonexistent/kresmusic-test-track.flac")).is_none());
    }
}
