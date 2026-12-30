use kres_domain::CoreError;
use kres_net::NetworkClient;
use serde::{Deserialize, Serialize};

const WEB_REMIX_SEARCH_URL: &str = "https://music.youtube.com/youtubei/v1/search";

#[derive(Deserialize)]
struct SearchResponseWire {
    contents: Option<SearchContentsWire>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct SearchContentsWire {
    tabbed_search_results_renderer: Option<TabbedSearchWire>,
}

#[derive(Deserialize)]
struct TabbedSearchWire {
    #[serde(default)]
    tabs: Vec<TabEntryWire>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct TabEntryWire {
    tab_renderer: Option<TabRendererWire>,
}

#[derive(Deserialize)]
struct TabRendererWire {
    content: Option<TabContentWire>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct TabContentWire {
    section_list_renderer: Option<SectionListWire>,
}

#[derive(Deserialize)]
struct SectionListWire {
    #[serde(default)]
    contents: Vec<SectionEntryWire>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct SectionEntryWire {
    music_shelf_renderer: Option<MusicShelfWire>,
}

#[derive(Deserialize)]
struct MusicShelfWire {
    #[serde(default)]
    contents: Vec<ShelfItemWire>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct ShelfItemWire {
    music_responsive_list_item_renderer: Option<ListItemRendererWire>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct ListItemRendererWire {
    playlist_item_data: Option<PlaylistItemDataWire>,
    #[serde(default)]
    flex_columns: Vec<FlexColumnWire>,
    thumbnail: Option<ThumbnailWrapperWire>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct PlaylistItemDataWire {
    video_id: Option<String>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct FlexColumnWire {
    music_responsive_list_item_flex_column_renderer: Option<FlexColumnRendererWire>,
}

#[derive(Deserialize)]
struct FlexColumnRendererWire {
    text: Option<RunsContainerWire>,
}

#[derive(Deserialize)]
struct RunsContainerWire {
    #[serde(default)]
    runs: Vec<TextRunWire>,
}

#[derive(Deserialize)]
struct TextRunWire {
    text: Option<String>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct ThumbnailWrapperWire {
    music_thumbnail_renderer: Option<MusicThumbnailRendererWire>,
}

#[derive(Deserialize)]
struct MusicThumbnailRendererWire {
    thumbnail: Option<ThumbnailListWire>,
}

#[derive(Deserialize)]
struct ThumbnailListWire {
    #[serde(default)]
    thumbnails: Vec<ThumbnailWire>,
}

#[derive(Deserialize)]
struct ThumbnailWire {
    url: Option<String>,
}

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
                    client_version: "1.20260707.12.00",
                    hl: "en",
                    gl: "US",
                },
            },
            query: trimmed,
            params: "EgWKAQIIAWoKEAMQBBAJEAoQBQ%3D%3D",
        };

        let resp = net
            .client()
            .post(WEB_REMIX_SEARCH_URL)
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

        let bytes = resp
            .bytes()
            .await
            .map_err(|e| CoreError::Network(format!("Failed reading InnerTube response: {e}")))?;

        extract_tracks_from_search_bytes(&bytes, limit)
    }
}

/// Parses InnerTube `/search` JSON directly into minimal typed structs, skipping >95% of
/// unused fields in-place without allocating a `serde_json::Value` DOM.
pub fn extract_tracks_from_search_bytes(
    bytes: &[u8],
    limit: usize,
) -> Result<Vec<InnerTubeTrack>, CoreError> {
    if limit == 0 {
        return Ok(Vec::new());
    }
    let parsed: SearchResponseWire = serde_json::from_slice(bytes)
        .map_err(|e| CoreError::Network(format!("Invalid InnerTube JSON: {e}")))?;

    let mut out = Vec::with_capacity(limit.min(64));
    let Some(tabs) = parsed
        .contents
        .and_then(|c| c.tabbed_search_results_renderer)
        .map(|t| t.tabs)
    else {
        return Ok(out);
    };

    for tab in tabs {
        let Some(sections) = tab
            .tab_renderer
            .and_then(|t| t.content)
            .and_then(|c| c.section_list_renderer)
            .map(|s| s.contents)
        else {
            continue;
        };
        for section in sections {
            let Some(items) = section.music_shelf_renderer.map(|s| s.contents) else {
                continue;
            };
            for item in items {
                if out.len() >= limit {
                    return Ok(out);
                }
                let Some(mut renderer) = item.music_responsive_list_item_renderer else {
                    continue;
                };
                let Some(video_id) = renderer.playlist_item_data.and_then(|d| d.video_id) else {
                    continue;
                };
                let mut cols = renderer.flex_columns.drain(..);
                let title = first_run_text(cols.next()).unwrap_or_else(|| "Unknown".to_string());
                let artist =
                    first_run_text(cols.next()).unwrap_or_else(|| "Unknown Artist".to_string());
                let artwork_url = renderer
                    .thumbnail
                    .and_then(|t| t.music_thumbnail_renderer)
                    .and_then(|r| r.thumbnail)
                    .and_then(|list| list.thumbnails.into_iter().last())
                    .and_then(|t| t.url);

                out.push(InnerTubeTrack {
                    video_id,
                    title,
                    artist,
                    album: None,
                    artwork_url,
                });
            }
        }
    }
    Ok(out)
}

fn first_run_text(col: Option<FlexColumnWire>) -> Option<String> {
    col?.music_responsive_list_item_flex_column_renderer?
        .text?
        .runs
        .into_iter()
        .next()?
        .text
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
                    .pointer(
                        "/flexColumns/0/musicResponsiveListItemFlexColumnRenderer/text/runs/0/text",
                    )
                    .and_then(|v| v.as_str())
                    .unwrap_or("Unknown")
                    .to_string();
                let artist = renderer
                    .pointer(
                        "/flexColumns/1/musicResponsiveListItemFlexColumnRenderer/text/runs/0/text",
                    )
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

        let raw = serde_json::to_vec(&fixture).unwrap();
        let typed = extract_tracks_from_search_bytes(&raw, 10).unwrap();
        assert_eq!(typed, tracks);
        assert!(
            extract_tracks_from_search_bytes(&raw, 0)
                .unwrap()
                .is_empty()
        );
    }
}
