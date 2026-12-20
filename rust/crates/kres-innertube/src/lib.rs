use kres_domain::CoreError;
use kres_net::NetworkClient;
use serde::{Deserialize, Serialize};

const WEB_REMIX_BASE: &str = "https://music.youtube.com/youtubei/v1";

#[derive(Serialize)]
struct SearchRequest<'a> {
    context: SearchContext,
    query: &'a str,
    params: &'static str,
}

#[derive(Serialize)]
struct SearchContext {
    client: SearchClientInfo,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct SearchClientInfo {
    client_name: &'static str,
    client_version: &'static str,
    hl: &'static str,
    gl: &'static str,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct InnerTubeTrack {
    pub video_id: String,
    pub title: String,
    pub artist: String,
    pub album: Option<String>,
    pub artwork_url: Option<String>,
}

/// Proxy-aware InnerTube client (clean-room foundation for M3 migration).
pub struct InnerTubeClient;

impl InnerTubeClient {
    /// Searches YouTube Music songs using `WEB_REMIX` client context via `kres-net`.
    pub async fn search_songs(
        net: &NetworkClient,
        query: &str,
        limit: usize,
    ) -> Result<Vec<InnerTubeTrack>, CoreError> {
        let trimmed = query.trim();
        if trimmed.is_empty() || limit == 0 {
            return Ok(Vec::new());
        }

        let body = SearchRequest {
            context: SearchContext {
                client: SearchClientInfo {
                    client_name: "WEB_REMIX",
                    client_version: "1.20250101.01.00",
                    hl: "en",
                    gl: "US",
                },
            },
            query: trimmed,
            params: "EgWKAQIIAWoKEAMQBBAJEAoQBQ%3D%3D",
        };

        let resp = net
            .client()
            .post(format!("{WEB_REMIX_BASE}/search"))
            .header("Origin", "https://music.youtube.com")
            .header("Referer", "https://music.youtube.com/")
            .json(&body)
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("InnerTube search failed: {e}")))?;

        if !resp.status().is_success() {
            return Err(CoreError::Network(format!(
                "InnerTube search returned HTTP {}",
                resp.status()
            )));
        }

        let json: serde_json::Value = resp
            .json()
            .await
            .map_err(|e| CoreError::Network(format!("Invalid InnerTube JSON: {e}")))?;

        Ok(extract_tracks_from_search(&json, limit))
    }
}

pub fn extract_tracks_from_search(root: &serde_json::Value, limit: usize) -> Vec<InnerTubeTrack> {
    if limit == 0 {
        return Vec::new();
    }
    let mut out = Vec::with_capacity(limit.min(64));
    let Some(tabs) = root
        .pointer("/contents/tabbedSearchResultsRenderer/tabs")
        .and_then(|v| v.as_array())
    else {
        return out;
    };

    for tab in tabs {
        let Some(sections) = tab
            .pointer("/tabRenderer/content/sectionListRenderer/contents")
            .and_then(|v| v.as_array())
        else {
            continue;
        };
        for section in sections {
            let Some(items) = section
                .pointer("/musicShelfRenderer/contents")
                .and_then(|v| v.as_array())
            else {
                continue;
            };
            for item in items {
                if out.len() >= limit {
                    return out;
                }
                let Some(renderer) = item.get("musicResponsiveListItemRenderer") else {
                    continue;
                };
                let Some(video_id) = renderer
                    .pointer("/playlistItemData/videoId")
                    .and_then(|v| v.as_str())
                else {
                    continue;
                };
                let title = renderer
                    .pointer("/flexColumns/0/musicResponsiveListItemFlexColumnRenderer/text/runs/0/text")
                    .and_then(|v| v.as_str())
                    .unwrap_or("Unknown")
                    .to_string();
                let artist = renderer
                    .pointer("/flexColumns/1/musicResponsiveListItemFlexColumnRenderer/text/runs/0/text")
                    .and_then(|v| v.as_str())
                    .unwrap_or("Unknown Artist")
                    .to_string();
                let artwork_url = renderer
                    .pointer("/thumbnail/musicThumbnailRenderer/thumbnail/thumbnails")
                    .and_then(|v| v.as_array())
                    .and_then(|arr| arr.last())
                    .and_then(|t| t.get("url"))
                    .and_then(|v| v.as_str())
                    .map(str::to_string);

                out.push(InnerTubeTrack {
                    video_id: video_id.to_string(),
                    title,
                    artist,
                    album: None,
                    artwork_url,
                });
            }
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn parses_music_shelf_tracks() {
        let fixture = json!({
            "contents": {
                "tabbedSearchResultsRenderer": {
                    "tabs": [{
                        "tabRenderer": {
                            "content": {
                                "sectionListRenderer": {
                                    "contents": [{
                                        "musicShelfRenderer": {
                                            "contents": [{
                                                "musicResponsiveListItemRenderer": {
                                                    "playlistItemData": { "videoId": "abc123" },
                                                    "flexColumns": [
                                                        { "musicResponsiveListItemFlexColumnRenderer": { "text": { "runs": [{ "text": "Nude" }] } } },
                                                        { "musicResponsiveListItemFlexColumnRenderer": { "text": { "runs": [{ "text": "Radiohead" }] } } }
                                                    ],
                                                    "thumbnail": {
                                                        "musicThumbnailRenderer": {
                                                            "thumbnail": { "thumbnails": [{ "url": "https://img/thumb.jpg" }] }
                                                        }
                                                    }
                                                }
                                            }]
                                        }
                                    }]
                                }
                            }
                        }
                    }]
                }
            }
        });
        let tracks = extract_tracks_from_search(&fixture, 10);
        assert_eq!(tracks.len(), 1);
        assert_eq!(tracks[0].video_id, "abc123");
        assert_eq!(tracks[0].title, "Nude");
        assert_eq!(tracks[0].artist, "Radiohead");
        assert!(extract_tracks_from_search(&fixture, 0).is_empty());
    }
}
