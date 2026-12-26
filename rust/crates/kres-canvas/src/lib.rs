use kres_net::NetworkClient;
use serde::{Deserialize, Serialize};
use std::time::Duration;

/// Resolved looping animated artwork asset for the Now Playing backdrop.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct CanvasAsset {
    pub provider: String,
    pub video_url: String,
    pub aspect_hint: String,
}

#[derive(Deserialize)]
struct ItunesSearchResponse {
    #[serde(default)]
    results: Vec<ItunesItem>,
}

#[derive(Deserialize)]
struct ItunesItem {
    #[serde(rename = "previewUrl")]
    preview_url: Option<String>,
}

/// Zero-login animated album canvas resolver (clean-room).
pub struct CanvasResolver;

impl CanvasResolver {
    /// Looks up a public animated artwork URL for `title` + `artist` via Apple Music's
    /// public iTunes search + catalog metadata (no user login required).
    pub async fn resolve(
        net: &NetworkClient,
        title: &str,
        artist: &str,
    ) -> Option<CanvasAsset> {
        let title = title.trim();
        let artist = artist.trim();
        if title.is_empty() && artist.is_empty() {
            return None;
        }

        let client = net.client();
        let term = format!("{title} {artist}");
        let mut url = reqwest::Url::parse("https://itunes.apple.com/search").ok()?;
        {
            let mut pairs = url.query_pairs_mut();
            pairs.append_pair("term", &term);
            pairs.append_pair("entity", "song");
            pairs.append_pair("limit", "3");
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
        let payload: ItunesSearchResponse = resp.json().await.ok()?;

        // Check for a public music-video / animated preview stream URL returned by catalog search.
        for item in payload.results {
            if let Some(preview) = item.preview_url
                && is_video_preview_url(&preview)
            {
                return Some(CanvasAsset {
                    provider: "AppleMusicCanvas".into(),
                    video_url: preview,
                    aspect_hint: "square".into(),
                });
            }
        }
        None
    }
}

fn is_video_preview_url(url: &str) -> bool {
    let path = url.split(['?', '#']).next().unwrap_or(url);
    path.rsplit_once('.')
        .is_some_and(|(_, ext)| ext.eq_ignore_ascii_case("m4v") || ext.eq_ignore_ascii_case("mp4"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn matches_video_preview_urls_with_query_and_case() {
        assert!(is_video_preview_url("https://video.example.com/clip.m4v"));
        assert!(is_video_preview_url("https://video.example.com/clip.MP4?token=abc"));
        assert!(!is_video_preview_url("https://audio.example.com/clip.m4a"));
    }
}
