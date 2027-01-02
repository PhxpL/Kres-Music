use kres_audio::{SleepTimer, SleepTimerMode};
use kres_canvas::CanvasResolver;
use kres_domain::{CoreError, ProxyConfig, ProxyProtocol, SecretStore};
use kres_innertube::InnerTubeClient;
use kres_integrations::ListenBrainzClient;
use kres_library::{DownloadRequest, LibraryService};
use kres_lyrics::{LyricsDocument, LyricsQuery, LyricsRepository};
use kres_net::NetworkClient;
use kres_stats::{PlayEventInput, StatsService};
use kres_store::KresStore;
use std::path::Path;
use std::sync::{Arc, Mutex, MutexGuard};
use tokio::runtime::{Builder as RuntimeBuilder, Runtime};

uniffi::setup_scaffolding!();

const PROXY_PASSWORD_SECRET_KEY: &str = "network.proxy.password";
const LYRICS_CACHE_TTL_SECS: i64 = 30 * 86_400;

#[derive(Debug, thiserror::Error, uniffi::Error)]
pub enum KresFfiError {
    #[error("{detail}")]
    Core { detail: String },
}

impl From<CoreError> for KresFfiError {
    fn from(value: CoreError) -> Self {
        Self::Core {
            detail: value.to_string(),
        }
    }
}

#[derive(Debug, Clone, Copy, uniffi::Enum)]
pub enum FfiProxyProtocol {
    Off,
    Http,
    Socks5,
}

impl From<FfiProxyProtocol> for ProxyProtocol {
    fn from(p: FfiProxyProtocol) -> Self {
        match p {
            FfiProxyProtocol::Off => ProxyProtocol::Off,
            FfiProxyProtocol::Http => ProxyProtocol::Http,
            FfiProxyProtocol::Socks5 => ProxyProtocol::Socks5,
        }
    }
}

impl From<ProxyProtocol> for FfiProxyProtocol {
    fn from(p: ProxyProtocol) -> Self {
        match p {
            ProxyProtocol::Off => FfiProxyProtocol::Off,
            ProxyProtocol::Http => FfiProxyProtocol::Http,
            ProxyProtocol::Socks5 => FfiProxyProtocol::Socks5,
        }
    }
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct FfiProxyConfig {
    pub protocol: FfiProxyProtocol,
    pub host: String,
    pub port: u16,
    pub username: Option<String>,
    pub has_password: bool,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct FfiProxyTestResult {
    pub ok: bool,
    pub endpoint: String,
    pub latency_ms: u64,
    pub status_code: Option<u16>,
    pub message: String,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct FfiLyricWord {
    pub text: String,
    pub start_ms: u64,
    pub end_ms: u64,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct FfiLyricLine {
    pub time_ms: u64,
    pub end_ms: Option<u64>,
    pub text: String,
    pub is_background: bool,
    pub words: Vec<FfiLyricWord>,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct FfiLyricsDocument {
    pub provider: String,
    pub sync_type: String,
    pub lines: Vec<FfiLyricLine>,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct FfiTranslatedLyrics {
    pub source_lang: String,
    pub target_lang: String,
    pub already_in_target_lang: bool,
    pub lines: Vec<FfiLyricLine>,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct FfiCanvasAsset {
    pub provider: String,
    pub video_url: String,
    pub aspect_hint: String,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct FfiDownloadRecord {
    pub track_id: String,
    pub title: String,
    pub artists_json: String,
    pub album: Option<String>,
    pub file_path: String,
    pub codec: Option<String>,
    pub bitrate_kbps: Option<u32>,
    pub size_bytes: u64,
    pub status: String,
    pub downloaded_at: i64,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct FfiLocalTrack {
    pub id: String,
    pub file_path: String,
    pub title: String,
    pub artist: Option<String>,
    pub album: Option<String>,
    pub duration_ms: Option<u64>,
    pub codec: Option<String>,
    pub sample_rate: Option<u32>,
    pub bit_depth: Option<u16>,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct FfiPlay {
    pub track_id: String,
    pub title: String,
    pub artist: Option<String>,
    pub album: Option<String>,
    pub started_at: i64,
    pub listened_ms: u64,
    pub completed: bool,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct FfiReplayEntry {
    pub key: String,
    pub label: String,
    pub subtitle: Option<String>,
    pub play_count: u32,
    pub total_ms: u64,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct FfiReplaySummary {
    pub total_plays: u32,
    pub total_minutes: u64,
    pub top_tracks: Vec<FfiReplayEntry>,
    pub top_artists: Vec<FfiReplayEntry>,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct FfiInnerTubeTrack {
    pub video_id: String,
    pub title: String,
    pub artist: String,
    pub album: Option<String>,
    pub artwork_url: Option<String>,
}

#[derive(Debug, Clone, Copy, uniffi::Enum)]
pub enum FfiSleepTimerMode {
    Off,
    Seconds { secs: u64 },
    EndOfTrack,
}

#[derive(Debug, Clone, Copy, uniffi::Record)]
pub struct FfiSleepTimerTick {
    pub gain: f32,
    pub should_pause: bool,
    pub remaining_secs: u64,
}

fn to_ffi_lines(lines: Vec<kres_lyrics::LyricLine>) -> Vec<FfiLyricLine> {
    lines
        .into_iter()
        .map(|l| FfiLyricLine {
            time_ms: l.time_ms,
            end_ms: l.end_ms,
            text: l.text,
            is_background: l.is_background,
            words: l
                .words
                .into_iter()
                .map(|w| FfiLyricWord {
                    text: w.text,
                    start_ms: w.start_ms,
                    end_ms: w.end_ms,
                })
                .collect(),
        })
        .collect()
}

fn from_ffi_lines(lines: Vec<FfiLyricLine>) -> Vec<kres_lyrics::LyricLine> {
    lines
        .into_iter()
        .map(|l| kres_lyrics::LyricLine {
            time_ms: l.time_ms,
            end_ms: l.end_ms,
            text: l.text,
            is_background: l.is_background,
            words: l
                .words
                .into_iter()
                .map(|w| kres_lyrics::LyricWord {
                    text: w.text,
                    start_ms: w.start_ms,
                    end_ms: w.end_ms,
                })
                .collect(),
        })
        .collect()
}

/// Implemented on the Swift side using macOS Keychain (`KeychainSecretStore`).
#[uniffi::export(callback_interface)]
pub trait FfiSecretStore: Send + Sync {
    fn get_secret(&self, key: String) -> Option<String>;
    fn set_secret(&self, key: String, value: String) -> bool;
    fn delete_secret(&self, key: String) -> bool;
}

struct SecretStoreAdapter(Arc<dyn FfiSecretStore>);

impl SecretStore for SecretStoreAdapter {
    fn get(&self, key: &str) -> Result<Option<String>, CoreError> {
        Ok(self.0.get_secret(key.to_string()))
    }

    fn set(&self, key: &str, value: &str) -> Result<(), CoreError> {
        if self.0.set_secret(key.to_string(), value.to_string()) {
            Ok(())
        } else {
            Err(CoreError::SecretStore(format!(
                "Failed to save secret '{key}'"
            )))
        }
    }

    fn delete(&self, key: &str) -> Result<(), CoreError> {
        if self.0.delete_secret(key.to_string()) {
            Ok(())
        } else {
            Err(CoreError::SecretStore(format!(
                "Failed to delete secret '{key}'"
            )))
        }
    }
}

/// Main handle held by SwiftUI `AppState`.
#[derive(uniffi::Object)]
pub struct KresCoreHandle {
    store: Arc<KresStore>,
    net: Arc<NetworkClient>,
    secrets: Arc<dyn SecretStore>,
    sleep_timer: Mutex<SleepTimer>,
    rt: Runtime,
}

fn open_startup_network(
    store: &KresStore,
    secrets: &dyn SecretStore,
) -> Result<NetworkClient, CoreError> {
    let mut proxy_cfg = store.load_proxy_config_non_secret()?;
    if proxy_cfg.protocol != ProxyProtocol::Off {
        proxy_cfg.password = secrets.get(PROXY_PASSWORD_SECRET_KEY)?;
    }
    NetworkClient::new(proxy_cfg)
}

#[uniffi::export]
impl KresCoreHandle {
    #[uniffi::constructor]
    pub fn open(
        db_path: String,
        secret_store: Box<dyn FfiSecretStore>,
    ) -> Result<Arc<Self>, KresFfiError> {
        let store = KresStore::open(db_path)?;
        let secrets: Arc<dyn SecretStore> = Arc::new(SecretStoreAdapter(Arc::from(secret_store)));

        // Fail closed: never fall back to a direct connection if an enabled proxy fails to load or build.
        let net = open_startup_network(&store, secrets.as_ref())?;

        // Best-effort startup maintenance: prune expired lyrics cache rows.
        let _ = store.prune_expired_lyrics(LYRICS_CACHE_TTL_SECS);

        let rt = RuntimeBuilder::new_multi_thread()
            .worker_threads(2)
            .max_blocking_threads(4)
            .thread_name("kres-rt")
            .enable_all()
            .build()
            .map_err(|e| KresFfiError::Core {
                detail: format!("Failed to start Tokio runtime: {e}"),
            })?;

        Ok(Arc::new(Self {
            store: Arc::new(store),
            net: Arc::new(net),
            secrets,
            sleep_timer: Mutex::new(SleepTimer::default()),
            rt,
        }))
    }

    /// Quick health check confirming Rust core + SQLite schema version.
    pub fn ping(&self) -> Result<String, KresFfiError> {
        let schema = self.store.schema_version()?;
        let endpoint = self.net.current_proxy().redacted_endpoint();
        Ok(format!(
            "kres-core v{} · SQLite schema v{} · Route: {}",
            env!("CARGO_PKG_VERSION"),
            schema,
            endpoint
        ))
    }

    pub fn get_proxy_config(&self) -> Result<FfiProxyConfig, KresFfiError> {
        let cfg = self.store.load_proxy_config_non_secret()?;
        let has_password = self
            .secrets
            .get(PROXY_PASSWORD_SECRET_KEY)?
            .is_some_and(|s| !s.is_empty());
        Ok(FfiProxyConfig {
            protocol: cfg.protocol.into(),
            host: cfg.host,
            port: cfg.port,
            username: cfg.username,
            has_password,
        })
    }

    /// Saves proxy config (password goes ONLY to macOS Keychain via `SecretStore`) and evicts HTTP pools.
    /// Validates and builds the HTTP client BEFORE mutating Keychain, SQLite, or the active pool.
    pub fn save_proxy_config(
        &self,
        protocol: FfiProxyProtocol,
        host: String,
        port: u16,
        username: Option<String>,
        new_password: Option<String>,
        clear_password: bool,
    ) -> Result<FfiProxyConfig, KresFfiError> {
        let new_pw = new_password.filter(|s| !s.is_empty());
        let has_new_pw = new_pw.is_some();
        let password = if clear_password {
            None
        } else if let Some(pw) = new_pw {
            Some(pw)
        } else {
            self.secrets.get(PROXY_PASSWORD_SECRET_KEY)?
        };

        let cfg = ProxyConfig {
            protocol: protocol.into(),
            host: host.trim().to_string(),
            port,
            username: username
                .map(|s| s.trim().to_string())
                .filter(|s| !s.is_empty()),
            password,
        };
        let new_client = kres_net::build_client(&cfg)?;

        // Persist non-secret fields and Keychain secret only after config + client build succeed.
        self.store.save_proxy_config_non_secret(&cfg)?;
        if clear_password {
            self.secrets.delete(PROXY_PASSWORD_SECRET_KEY)?;
        } else if has_new_pw && let Some(pw) = cfg.password.as_deref() {
            self.secrets.set(PROXY_PASSWORD_SECRET_KEY, pw)?;
        }

        let response = FfiProxyConfig {
            protocol: cfg.protocol.into(),
            host: cfg.host.clone(),
            port: cfg.port,
            username: cfg.username.clone(),
            has_password: cfg.password.is_some(),
        };
        self.net.apply_validated_proxy(cfg, new_client);
        Ok(response)
    }

    /// Probes the given proxy endpoint without changing the active app configuration.
    pub async fn test_proxy_connection(
        &self,
        protocol: FfiProxyProtocol,
        host: String,
        port: u16,
        username: Option<String>,
        password_override: Option<String>,
    ) -> FfiProxyTestResult {
        let password = password_override
            .filter(|s| !s.is_empty())
            .or_else(|| self.secrets.get(PROXY_PASSWORD_SECRET_KEY).ok().flatten());

        let cfg = ProxyConfig {
            protocol: protocol.into(),
            host: host.trim().to_string(),
            port,
            username: username
                .map(|s| s.trim().to_string())
                .filter(|s| !s.is_empty()),
            password,
        };

        let res = match self
            .rt
            .spawn(async move {
                NetworkClient::test_proxy(&cfg, "https://music.youtube.com/generate_204").await
            })
            .await
        {
            Ok(res) => res,
            Err(e) => {
                return FfiProxyTestResult {
                    ok: false,
                    endpoint: "https://music.youtube.com/generate_204".to_string(),
                    latency_ms: 0,
                    status_code: None,
                    message: format!("Proxy test task failed: {e}"),
                };
            }
        };

        FfiProxyTestResult {
            ok: res.ok,
            endpoint: res.endpoint,
            latency_ms: res.latency_ms,
            status_code: res.status_code,
            message: res.message,
        }
    }

    /// Multi-provider lyrics waterfall (BetterLyrics -> lrc.red -> SimpMusic -> LRCLIB).
    pub async fn fetch_lyrics(
        &self,
        track_id: String,
        title: String,
        artist: String,
        album: Option<String>,
        duration_secs: Option<u32>,
    ) -> Option<FfiLyricsDocument> {
        let net = Arc::clone(&self.net);
        let query = LyricsQuery {
            track_id,
            title,
            artist,
            album,
            duration_secs,
        };
        let doc = self
            .rt
            .spawn(async move { LyricsRepository::fetch(&net, &query).await })
            .await
            .ok()??;
        Some(FfiLyricsDocument {
            provider: doc.provider,
            sync_type: doc.sync_type,
            lines: to_ffi_lines(doc.lines),
        })
    }

    /// On-demand lyrics translation preserving original timestamps and word-progress timing.
    pub async fn translate_lyrics(
        &self,
        document: FfiLyricsDocument,
        target_lang: String,
    ) -> Result<FfiTranslatedLyrics, KresFfiError> {
        let net = Arc::clone(&self.net);
        let doc = LyricsDocument {
            provider: document.provider,
            sync_type: document.sync_type,
            lines: from_ffi_lines(document.lines),
        };
        let translated = self
            .rt
            .spawn(async move { LyricsRepository::translate(&net, &doc, &target_lang).await })
            .await
            .map_err(|e| KresFfiError::Core {
                detail: format!("Translation task failed: {e}"),
            })??;
        Ok(FfiTranslatedLyrics {
            source_lang: translated.source_lang,
            target_lang: translated.target_lang,
            already_in_target_lang: translated.already_in_target_lang,
            lines: to_ffi_lines(translated.lines),
        })
    }

    /// Zero-login animated album canvas lookup.
    pub async fn resolve_canvas(&self, title: String, artist: String) -> Option<FfiCanvasAsset> {
        let net = Arc::clone(&self.net);
        let asset = self
            .rt
            .spawn(async move { CanvasResolver::resolve(&net, &title, &artist).await })
            .await
            .ok()??;
        Some(FfiCanvasAsset {
            provider: asset.provider,
            video_url: asset.video_url,
            aspect_hint: asset.aspect_hint,
        })
    }

    /// Downloads a track stream to `dest_dir` via `kres-net` and saves metadata in SQLite.
    #[allow(clippy::too_many_arguments)]
    pub async fn download_track(
        &self,
        track_id: String,
        title: String,
        artists_json: String,
        album: Option<String>,
        stream_url: String,
        extension: String,
        codec: Option<String>,
        bitrate_kbps: Option<u32>,
        dest_dir: String,
    ) -> Result<FfiDownloadRecord, KresFfiError> {
        let net = Arc::clone(&self.net);
        let store = Arc::clone(&self.store);
        let rec = self
            .rt
            .spawn(async move {
                let req = DownloadRequest {
                    track_id: &track_id,
                    title: &title,
                    artists_json: &artists_json,
                    album: album.as_deref(),
                    stream_url: &stream_url,
                    extension: &extension,
                    codec: codec.as_deref(),
                    bitrate_kbps,
                    dest_dir: Path::new(&dest_dir),
                };
                LibraryService::download_track(&net, &store, &req).await
            })
            .await
            .map_err(|e| KresFfiError::Core {
                detail: format!("Download task failed: {e}"),
            })??;
        Ok(FfiDownloadRecord {
            track_id: rec.track_id,
            title: rec.title,
            artists_json: rec.artists_json,
            album: rec.album,
            file_path: rec.file_path,
            codec: rec.codec,
            bitrate_kbps: rec.bitrate_kbps,
            size_bytes: rec.size_bytes,
            status: rec.status,
            downloaded_at: rec.downloaded_at,
        })
    }

    pub fn list_downloads(&self) -> Result<Vec<FfiDownloadRecord>, KresFfiError> {
        Ok(self
            .store
            .list_downloads()?
            .into_iter()
            .map(|r| FfiDownloadRecord {
                track_id: r.track_id,
                title: r.title,
                artists_json: r.artists_json,
                album: r.album,
                file_path: r.file_path,
                codec: r.codec,
                bitrate_kbps: r.bitrate_kbps,
                size_bytes: r.size_bytes,
                status: r.status,
                downloaded_at: r.downloaded_at,
            })
            .collect())
    }

    pub fn delete_download(&self, track_id: String) -> Result<(), KresFfiError> {
        LibraryService::delete_download(&self.store, &track_id)?;
        Ok(())
    }

    /// Scans a local music folder recursively and indexes supported audio files into SQLite.
    pub fn scan_local_folder(&self, folder_path: String) -> Result<u32, KresFfiError> {
        let count = LibraryService::scan_local_folder(&self.store, Path::new(&folder_path))?;
        Ok(u32::try_from(count).unwrap_or(u32::MAX))
    }

    pub fn list_local_tracks(&self) -> Result<Vec<FfiLocalTrack>, KresFfiError> {
        Ok(self
            .store
            .list_local_tracks()?
            .into_iter()
            .map(|t| FfiLocalTrack {
                id: t.id,
                file_path: t.file_path,
                title: t.title,
                artist: t.artist,
                album: t.album,
                duration_ms: t.duration_ms,
                codec: t.codec,
                sample_rate: t.sample_rate,
                bit_depth: t.bit_depth,
            })
            .collect())
    }

    /// Records a listening event for Replay stats (respects Private Session and >=30s qualification).
    #[allow(clippy::too_many_arguments)]
    pub fn record_play(
        &self,
        track_id: String,
        source: String,
        title: String,
        artist: Option<String>,
        album: Option<String>,
        listened_ms: u64,
        completed: bool,
        private_session: bool,
    ) -> Result<bool, KresFfiError> {
        let input = PlayEventInput {
            track_id: &track_id,
            source: &source,
            title: &title,
            artist: artist.as_deref(),
            album: album.as_deref(),
            listened_ms,
            completed,
            private_session,
        };
        Ok(StatsService::record_play(&self.store, &input)?)
    }

    /// Listening events of the last `days`, newest first.
    pub fn recent_plays(&self, days: u32) -> Result<Vec<FfiPlay>, KresFfiError> {
        let since = kres_store::now_unix_secs().saturating_sub(i64::from(days).saturating_mul(86_400));
        Ok(self
            .store
            .list_play_events_since(since)?
            .into_iter()
            .map(|p| FfiPlay {
                track_id: p.track_id,
                title: p.title,
                artist: p.artist,
                album: p.album,
                started_at: p.started_at,
                listened_ms: p.listened_ms,
                completed: p.completed,
            })
            .collect())
    }

    /// Deletes every recorded listening event.
    pub fn clear_history(&self) -> Result<(), KresFfiError> {
        Ok(self.store.clear_play_events()?)
    }

    pub fn compute_replay(&self, days: u32, limit: u32) -> Result<FfiReplaySummary, KresFfiError> {
        let summary = StatsService::compute_replay(&self.store, days, limit as usize)?;
        Ok(FfiReplaySummary {
            total_plays: summary.total_plays,
            total_minutes: summary.total_minutes,
            top_tracks: summary
                .top_tracks
                .into_iter()
                .map(|e| FfiReplayEntry {
                    key: e.key,
                    label: e.label,
                    subtitle: e.subtitle,
                    play_count: e.play_count,
                    total_ms: e.total_ms,
                })
                .collect(),
            top_artists: summary
                .top_artists
                .into_iter()
                .map(|e| FfiReplayEntry {
                    key: e.key,
                    label: e.label,
                    subtitle: e.subtitle,
                    play_count: e.play_count,
                    total_ms: e.total_ms,
                })
                .collect(),
        })
    }

    /// Proxy-aware InnerTube song search (M3 foundation).
    pub async fn search_songs(
        &self,
        query: String,
        limit: u32,
    ) -> Result<Vec<FfiInnerTubeTrack>, KresFfiError> {
        let net = Arc::clone(&self.net);
        let tracks = self
            .rt
            .spawn(async move { InnerTubeClient::search_songs(&net, &query, limit as usize).await })
            .await
            .map_err(|e| KresFfiError::Core {
                detail: format!("Search task failed: {e}"),
            })??;
        Ok(tracks
            .into_iter()
            .map(|t| FfiInnerTubeTrack {
                video_id: t.video_id,
                title: t.title,
                artist: t.artist,
                album: t.album,
                artwork_url: t.artwork_url,
            })
            .collect())
    }

    /// Sleep Timer controls (M4 Audio Labs).
    pub fn set_sleep_timer(&self, mode: FfiSleepTimerMode) {
        let mut timer = self.lock_sleep_timer();
        let mapped = match mode {
            FfiSleepTimerMode::Off => SleepTimerMode::Off,
            FfiSleepTimerMode::Seconds { secs } => SleepTimerMode::Seconds(secs),
            FfiSleepTimerMode::EndOfTrack => SleepTimerMode::EndOfTrack,
        };
        timer.set(mapped);
    }

    pub fn tick_sleep_timer(&self, elapsed_ms: u64) -> FfiSleepTimerTick {
        let mut timer = self.lock_sleep_timer();
        let (gain, should_pause) = timer.tick(elapsed_ms);
        FfiSleepTimerTick {
            gain,
            should_pause,
            remaining_secs: timer.remaining_secs(),
        }
    }

    pub fn sleep_timer_on_track_ended(&self) -> bool {
        let mut timer = self.lock_sleep_timer();
        timer.on_track_ended()
    }

    /// Proxy-aware ListenBrainz scrobble submission (M5).
    pub async fn submit_listenbrainz(
        &self,
        user_token: String,
        artist: String,
        title: String,
        album: Option<String>,
        listened_at_unix: i64,
    ) -> Result<(), KresFfiError> {
        let net = Arc::clone(&self.net);
        self.rt
            .spawn(async move {
                ListenBrainzClient::submit_listen(
                    &net,
                    &user_token,
                    &artist,
                    &title,
                    album.as_deref(),
                    listened_at_unix,
                )
                .await
            })
            .await
            .map_err(|e| KresFfiError::Core {
                detail: format!("ListenBrainz task failed: {e}"),
            })??;
        Ok(())
    }
}

impl KresCoreHandle {
    fn lock_sleep_timer(&self) -> MutexGuard<'_, SleepTimer> {
        self.sleep_timer.lock().unwrap_or_else(|e| e.into_inner())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::HashMap;
    use std::sync::atomic::{AtomicU64, Ordering};

    static TEST_DB_SEQ: AtomicU64 = AtomicU64::new(0);

    #[derive(Default)]
    struct MockSecretStore {
        map: Mutex<HashMap<String, String>>,
    }

    impl MockSecretStore {
        fn get_raw(&self, key: &str) -> Option<String> {
            self.map.lock().unwrap().get(key).cloned()
        }
    }

    impl FfiSecretStore for MockSecretStore {
        fn get_secret(&self, key: String) -> Option<String> {
            self.map.lock().unwrap().get(&key).cloned()
        }

        fn set_secret(&self, key: String, value: String) -> bool {
            self.map.lock().unwrap().insert(key, value);
            true
        }

        fn delete_secret(&self, key: String) -> bool {
            self.map.lock().unwrap().remove(&key);
            true
        }
    }

    fn temp_db_path() -> std::path::PathBuf {
        let seq = TEST_DB_SEQ.fetch_add(1, Ordering::Relaxed);
        std::env::temp_dir().join(format!("kres_ffi_test_{}_{seq}.db", std::process::id()))
    }

    #[test]
    fn invalid_proxy_save_does_not_mutate_keychain_or_active_proxy() {
        let db_path = temp_db_path();
        let secrets = Arc::new(MockSecretStore::default());

        struct SharedMock(Arc<MockSecretStore>);
        impl FfiSecretStore for SharedMock {
            fn get_secret(&self, key: String) -> Option<String> {
                self.0.get_secret(key)
            }
            fn set_secret(&self, key: String, value: String) -> bool {
                self.0.set_secret(key, value)
            }
            fn delete_secret(&self, key: String) -> bool {
                self.0.delete_secret(key)
            }
        }

        let handle = KresCoreHandle::open(
            db_path.to_string_lossy().into_owned(),
            Box::new(SharedMock(Arc::clone(&secrets))),
        )
        .unwrap();

        // Save valid proxy with password first.
        let saved = handle
            .save_proxy_config(
                FfiProxyProtocol::Socks5,
                "127.0.0.1".into(),
                1080,
                Some("alice".into()),
                Some("original-secret".into()),
                false,
            )
            .unwrap();
        assert!(saved.has_password);
        assert_eq!(
            secrets.get_raw(PROXY_PASSWORD_SECRET_KEY).as_deref(),
            Some("original-secret")
        );

        // Attempt invalid save with port=0 and clear_password=true -> must fail without touching Keychain.
        assert!(
            handle
                .save_proxy_config(
                    FfiProxyProtocol::Socks5,
                    "127.0.0.1".into(),
                    0,
                    Some("alice".into()),
                    None,
                    true,
                )
                .is_err()
        );
        assert_eq!(
            secrets.get_raw(PROXY_PASSWORD_SECRET_KEY).as_deref(),
            Some("original-secret")
        );

        // Attempt invalid save with bad host and new password -> must fail without overwriting Keychain.
        assert!(
            handle
                .save_proxy_config(
                    FfiProxyProtocol::Http,
                    "http://bad-host".into(),
                    8080,
                    None,
                    Some("new-secret".into()),
                    false,
                )
                .is_err()
        );
        assert_eq!(
            secrets.get_raw(PROXY_PASSWORD_SECRET_KEY).as_deref(),
            Some("original-secret")
        );

        let _ = std::fs::remove_file(&db_path);
        let _ = std::fs::remove_file(db_path.with_extension("db-wal"));
        let _ = std::fs::remove_file(db_path.with_extension("db-shm"));
    }

    #[test]
    fn ffi_roundtrips_ping_stats_and_sleep_timer() {
        let db_path = temp_db_path();
        let handle = KresCoreHandle::open(
            db_path.to_string_lossy().into_owned(),
            Box::new(MockSecretStore::default()),
        )
        .unwrap();

        assert!(handle.ping().unwrap().contains("SQLite schema v3"));
        assert!(
            handle
                .record_play(
                    "vid1".into(),
                    "youtube".into(),
                    "Nude".into(),
                    Some("Radiohead".into()),
                    Some("In Rainbows".into()),
                    120_000,
                    true,
                    false,
                )
                .unwrap()
        );
        let replay = handle.compute_replay(30, 10).unwrap();
        assert_eq!(replay.total_plays, 1);
        assert_eq!(replay.total_minutes, 2);
        handle.clear_history().unwrap();
        assert_eq!(handle.compute_replay(0, 10).unwrap().total_plays, 0);

        handle.set_sleep_timer(FfiSleepTimerMode::EndOfTrack);
        assert!(handle.sleep_timer_on_track_ended());
        assert!(!handle.sleep_timer_on_track_ended());

        let _ = std::fs::remove_file(&db_path);
        let _ = std::fs::remove_file(db_path.with_extension("db-wal"));
        let _ = std::fs::remove_file(db_path.with_extension("db-shm"));
    }

    #[test]
    fn startup_fails_closed_on_invalid_stored_proxy_config() {
        let db_path = temp_db_path();
        {
            let store = KresStore::open(&db_path).unwrap();
            store
                .save_proxy_config_non_secret(&ProxyConfig {
                    protocol: ProxyProtocol::Socks5,
                    host: "socks5://bad-host".into(),
                    port: 0,
                    username: None,
                    password: None,
                })
                .unwrap();
        }

        let res = KresCoreHandle::open(
            db_path.to_string_lossy().into_owned(),
            Box::new(MockSecretStore::default()),
        );
        assert!(
            res.is_err(),
            "invalid stored proxy must not fail open to direct"
        );

        let _ = std::fs::remove_file(&db_path);
        let _ = std::fs::remove_file(db_path.with_extension("db-wal"));
        let _ = std::fs::remove_file(db_path.with_extension("db-shm"));
    }

    #[test]
    fn startup_fails_closed_on_corrupt_stored_proxy_json() {
        let db_path = temp_db_path();
        {
            let store = KresStore::open(&db_path).unwrap();
            store
                .set_setting("network.proxy", "{not valid json")
                .unwrap();
        }

        let res = KresCoreHandle::open(
            db_path.to_string_lossy().into_owned(),
            Box::new(MockSecretStore::default()),
        );
        assert!(
            res.is_err(),
            "corrupt proxy config must not fail open to direct"
        );

        let _ = std::fs::remove_file(&db_path);
        let _ = std::fs::remove_file(db_path.with_extension("db-wal"));
        let _ = std::fs::remove_file(db_path.with_extension("db-shm"));
    }

    #[test]
    fn startup_loads_valid_stored_proxy_and_password() {
        let db_path = temp_db_path();
        {
            let store = KresStore::open(&db_path).unwrap();
            store
                .save_proxy_config_non_secret(&ProxyConfig {
                    protocol: ProxyProtocol::Http,
                    host: "127.0.0.1".into(),
                    port: 8888,
                    username: Some("alice".into()),
                    password: None,
                })
                .unwrap();
        }

        let secrets = MockSecretStore::default();
        secrets.set_secret(PROXY_PASSWORD_SECRET_KEY.into(), "pw123".into());

        let handle =
            KresCoreHandle::open(db_path.to_string_lossy().into_owned(), Box::new(secrets))
                .unwrap();
        assert_eq!(
            handle.net.current_proxy().password.as_deref(),
            Some("pw123")
        );
        assert!(handle.ping().unwrap().contains("http://127.0.0.1:8888"));

        let _ = std::fs::remove_file(&db_path);
        let _ = std::fs::remove_file(db_path.with_extension("db-wal"));
        let _ = std::fs::remove_file(db_path.with_extension("db-shm"));
    }

    #[test]
    fn startup_prunes_expired_lyrics_cache_rows() {
        let db_path = temp_db_path();
        let now = kres_store::now_unix_secs();
        {
            let store = KresStore::open(&db_path).unwrap();
            store
                .put_cached_lyrics(&kres_store::CachedLyricsRecord {
                    cache_key: "track:expired".into(),
                    provider: "LRCLIB".into(),
                    format: "lrc".into(),
                    payload: "[00:01.00]old".into(),
                    fetched_at: now - LYRICS_CACHE_TTL_SECS - 60,
                })
                .unwrap();
            store
                .put_cached_lyrics(&kres_store::CachedLyricsRecord {
                    cache_key: "track:fresh".into(),
                    provider: "lrc.red".into(),
                    format: "ttml".into(),
                    payload: "<tt/>".into(),
                    fetched_at: now,
                })
                .unwrap();
        }

        let handle = KresCoreHandle::open(
            db_path.to_string_lossy().into_owned(),
            Box::new(MockSecretStore::default()),
        )
        .unwrap();

        assert_eq!(
            handle
                .store
                .get_cached_lyrics("track:expired", i64::MAX / 2)
                .unwrap(),
            None
        );
        assert!(
            handle
                .store
                .get_cached_lyrics("track:fresh", LYRICS_CACHE_TTL_SECS)
                .unwrap()
                .is_some()
        );

        drop(handle);
        let _ = std::fs::remove_file(&db_path);
        let _ = std::fs::remove_file(db_path.with_extension("db-wal"));
        let _ = std::fs::remove_file(db_path.with_extension("db-shm"));
    }
}
