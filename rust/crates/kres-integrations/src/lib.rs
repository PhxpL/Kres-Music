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

fn build_submit_payload<'a>(
    artist: &'a str,
    title: &'a str,
    album: Option<&'a str>,
    listened_at_unix: i64,
) -> ListenBrainzSubmit<'a> {
    ListenBrainzSubmit {
        listen_type: "single",
        payload: [ListenBrainzItem {
            listened_at: listened_at_unix,
            track_metadata: ListenBrainzMetadata {
                artist_name: artist,
                track_name: title,
                release_name: album.filter(|s| !s.is_empty()),
            },
        }],
    }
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
            return Err(CoreError::SecretStore(
                "ListenBrainz token is missing.".into(),
            ));
        }
        let payload = build_submit_payload(artist, title, album, listened_at_unix);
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
    use kres_domain::ProxyConfig;
    use serde_json::json;

    #[test]
    fn serializes_single_listen_with_album() {
        let payload = build_submit_payload("Radiohead", "Nude", Some("In Rainbows"), 1_700_000_000);
        let value = serde_json::to_value(&payload).unwrap();
        assert_eq!(
            value,
            json!({
                "listen_type": "single",
                "payload": [{
                    "listened_at": 1_700_000_000,
                    "track_metadata": {
                        "artist_name": "Radiohead",
                        "track_name": "Nude",
                        "release_name": "In Rainbows"
                    }
                }]
            })
        );
    }

    #[test]
    fn omits_release_name_when_missing_or_empty() {
        let none_payload = build_submit_payload("Radiohead", "Nude", None, 42);
        let empty_payload = build_submit_payload("Radiohead", "Nude", Some(""), 42);

        let none_val = serde_json::to_value(&none_payload).unwrap();
        let empty_val = serde_json::to_value(&empty_payload).unwrap();

        let expected = json!({
            "listen_type": "single",
            "payload": [{
                "listened_at": 42,
                "track_metadata": {
                    "artist_name": "Radiohead",
                    "track_name": "Nude"
                }
            }]
        });
        assert_eq!(none_val, expected);
        assert_eq!(empty_val, expected);
        assert!(
            none_val["payload"][0]["track_metadata"]
                .get("release_name")
                .is_none()
        );
    }

    #[tokio::test]
    async fn rejects_blank_token_without_network_call() {
        let net = NetworkClient::new(ProxyConfig::disabled()).unwrap();
        for bad in ["", "   \t\n "] {
            let err = ListenBrainzClient::submit_listen(&net, bad, "Artist", "Title", None, 100)
                .await
                .unwrap_err();
            assert!(matches!(err, CoreError::SecretStore(_)));
        }
    }
}
