use kres_domain::CoreError;
use kres_net::NetworkClient;
use serde::{Deserialize, Serialize};
use serde_json::json;

/// Discord Rich Presence activity snapshot (clean-room model for M5).
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct DiscordPresencePayload {
    pub title: String,
    pub artist: String,
    pub album: Option<String>,
    pub artwork_url: Option<String>,
    pub start_timestamp: Option<i64>,
    pub end_timestamp: Option<i64>,
    pub is_playing: bool,
}

impl DiscordPresencePayload {
    pub fn to_ipc_activity_json(&self) -> serde_json::Value {
        let mut activity = json!({
            "type": 2, // Listening
            "details": self.title,
            "state": self.artist,
        });
        if let (Some(start), Some(end)) = (self.start_timestamp, self.end_timestamp)
            && self.is_playing
        {
            activity["timestamps"] = json!({ "start": start, "end": end });
        }
        if let Some(art) = self.artwork_url.as_deref().filter(|s| !s.is_empty()) {
            activity["assets"] = json!({
                "large_image": art,
                "large_text": self.album.as_deref().unwrap_or(&self.title)
            });
        }
        activity
    }
}

#[derive(Serialize)]
struct ListenBrainzSubmit<'a> {
    listen_type: &'static str,
    payload: [ListenBrainzItem<'a>; 1],
}

#[derive(Serialize)]
struct ListenBrainzItem<'a> {
    listened_at: i64,
    track_metadata: ListenBrainzMetadata<'a>,
}

#[derive(Serialize)]
struct ListenBrainzMetadata<'a> {
    artist_name: &'a str,
    track_name: &'a str,
    #[serde(skip_serializing_if = "Option::is_none")]
    release_name: Option<&'a str>,
}

/// ListenBrainz scrobbling client routed through `kres-net` (proxy-aware).
pub struct ListenBrainzClient;

impl ListenBrainzClient {
    pub async fn submit_listen(
        net: &NetworkClient,
        user_token: &str,
        artist: &str,
        title: &str,
        album: Option<&str>,
        listened_at_unix: i64,
    ) -> Result<(), CoreError> {
        let token = user_token.trim();
        if token.is_empty() {
            return Err(CoreError::SecretStore("ListenBrainz token is missing.".into()));
        }
        let payload = ListenBrainzSubmit {
            listen_type: "single",
            payload: [ListenBrainzItem {
                listened_at: listened_at_unix,
                track_metadata: ListenBrainzMetadata {
                    artist_name: artist,
                    track_name: title,
                    release_name: album.filter(|s| !s.is_empty()),
                },
            }],
        };
        let resp = net
            .client()
            .post("https://api.listenbrainz.org/1/submit-listens")
            .header("Authorization", format!("Token {token}"))
            .json(&payload)
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("ListenBrainz submit failed: {e}")))?;
        if !resp.status().is_success() {
            return Err(CoreError::Network(format!(
                "ListenBrainz returned HTTP {}",
                resp.status()
            )));
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn builds_discord_listening_activity_json() {
        let p = DiscordPresencePayload {
            title: "Nude".into(),
            artist: "Radiohead".into(),
            album: Some("In Rainbows".into()),
            artwork_url: Some("https://img/cover.jpg".into()),
            start_timestamp: Some(100),
            end_timestamp: Some(350),
            is_playing: true,
        };
        let v = p.to_ipc_activity_json();
        assert_eq!(v["type"], 2);
        assert_eq!(v["details"], "Nude");
        assert_eq!(v["state"], "Radiohead");
        assert_eq!(v["timestamps"]["end"], 350);
    }
}
