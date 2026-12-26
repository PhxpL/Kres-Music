use kres_domain::CoreError;
use kres_net::NetworkClient;
use serde::Serialize;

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
