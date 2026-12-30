use kres_domain::{CoreError, ProxyConfig, ProxyProtocol, ProxyTestResult};
use reqwest::{Client, Proxy};
use std::collections::HashMap;
use std::sync::{RwLock, RwLockReadGuard, RwLockWriteGuard};
use std::time::{Duration, Instant};

/// Shared fail-closed HTTP/SOCKS5 client factory with connection pool eviction on proxy change.
pub struct NetworkClient {
    state: RwLock<NetworkState>,
}

struct NetworkState {
    global_proxy: ProxyConfig,
    client: Client,
    /// Per-source host overrides (reserved for Phase 2 pluggable sources/addons).
    source_overrides: HashMap<String, ProxyConfig>,
}

impl NetworkClient {
    pub fn new(global_proxy: ProxyConfig) -> Result<Self, CoreError> {
        let client = build_client(&global_proxy)?;
        Ok(Self {
            state: RwLock::new(NetworkState {
                global_proxy,
                client,
                source_overrides: HashMap::new(),
            }),
        })
    }

    fn read_state(&self) -> RwLockReadGuard<'_, NetworkState> {
        self.state.read().unwrap_or_else(|e| e.into_inner())
    }

    fn write_state(&self) -> RwLockWriteGuard<'_, NetworkState> {
        self.state.write().unwrap_or_else(|e| e.into_inner())
    }

    /// Returns a cloned `reqwest::Client` using the active global proxy config.
    pub fn client(&self) -> Client {
        self.read_state().client.clone()
    }

    /// Replaces the active global proxy and evicts all pooled keep-alive connections.
    pub fn set_global_proxy(&self, config: ProxyConfig) -> Result<(), CoreError> {
        let new_client = build_client(&config)?;
        self.apply_validated_proxy(config, new_client);
        Ok(())
    }

    /// Atomically swaps in an already-validated proxy configuration and built client.
    pub fn apply_validated_proxy(&self, config: ProxyConfig, client: Client) {
        let mut guard = self.write_state();
        guard.global_proxy = config;
        guard.client = client;
    }

    pub fn current_proxy(&self) -> ProxyConfig {
        self.read_state().global_proxy.clone()
    }

    pub fn set_source_override(&self, host: String, config: ProxyConfig) -> Result<(), CoreError> {
        config.validate()?;
        let mut guard = self.write_state();
        guard.source_overrides.insert(host.to_lowercase(), config);
        Ok(())
    }

    pub fn clear_source_override(&self, host: &str) {
        let mut guard = self.write_state();
        guard.source_overrides.remove(&host.to_lowercase());
    }

    /// Tests connectivity through the provided proxy config without mutating the active client.
    pub async fn test_proxy(config: &ProxyConfig, test_url: &str) -> ProxyTestResult {
        let endpoint = config.redacted_endpoint();
        let valid_scheme = test_url.starts_with("https://") || test_url.starts_with("http://");
        if !valid_scheme {
            return ProxyTestResult {
                ok: false,
                endpoint,
                latency_ms: 0,
                status_code: None,
                message: "Only http:// and https:// test URLs are supported.".into(),
            };
        }
        let client = match build_client(config) {
            Ok(c) => c,
            Err(err) => {
                return ProxyTestResult {
                    ok: false,
                    endpoint,
                    latency_ms: 0,
                    status_code: None,
                    message: err.to_string(),
                };
            }
        };

        let start = Instant::now();
        match client
            .head(test_url)
            .timeout(Duration::from_secs(8))
            .send()
            .await
        {
            Ok(resp) => {
                let status = resp.status().as_u16();
                let latency_ms = u64::try_from(start.elapsed().as_millis()).unwrap_or(u64::MAX);
                let ok = resp.status().is_success() || resp.status().is_redirection();
                let message = if status == 407 {
                    "Proxy rejected credentials (HTTP 407).".into()
                } else if ok {
                    format!("Connected via {endpoint} ({latency_ms} ms).")
                } else {
                    format!("Reached {endpoint}, but got HTTP {status}.")
                };
                ProxyTestResult {
                    ok,
                    endpoint,
                    latency_ms,
                    status_code: Some(status),
                    message,
                }
            }
            Err(err) => {
                let latency_ms = u64::try_from(start.elapsed().as_millis()).unwrap_or(u64::MAX);
                ProxyTestResult {
                    ok: false,
                    endpoint,
                    latency_ms,
                    status_code: None,
                    message: format!("Connection failed: {err}"),
                }
            }
        }
    }
}

/// Builds a reqwest client. Fails closed if an enabled proxy is invalid.
pub fn build_client(config: &ProxyConfig) -> Result<Client, CoreError> {
    config.validate()?;

    let mut builder = Client::builder()
        .connect_timeout(Duration::from_secs(10))
        .timeout(Duration::from_secs(20))
        .pool_idle_timeout(Duration::from_secs(60))
        .user_agent("KresMusic/1.4 (macOS; arm64)");

    match config.protocol {
        ProxyProtocol::Off => {
            builder = builder.no_proxy();
        }
        ProxyProtocol::Http => {
            let url = format!("http://{}:{}", config.formatted_host(), config.port);
            let mut proxy = Proxy::all(&url)
                .map_err(|e| CoreError::InvalidProxy(format!("Invalid HTTP proxy URL: {e}")))?;
            if let Some(user) = config.username.as_deref().filter(|s| !s.is_empty()) {
                proxy = proxy.basic_auth(user, config.password.as_deref().unwrap_or(""));
            }
            builder = builder.proxy(proxy);
        }
        ProxyProtocol::Socks5 => {
            let url = format!("socks5h://{}:{}", config.formatted_host(), config.port);
            let mut proxy = Proxy::all(&url)
                .map_err(|e| CoreError::InvalidProxy(format!("Invalid SOCKS5 proxy URL: {e}")))?;
            if let Some(user) = config.username.as_deref().filter(|s| !s.is_empty()) {
                proxy = proxy.basic_auth(user, config.password.as_deref().unwrap_or(""));
            }
            builder = builder.proxy(proxy);
        }
    }

    builder
        .build()
        .map_err(|e| CoreError::Network(format!("Failed to build HTTP client: {e}")))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn disabled_proxy_builds_cleanly() {
        let client = NetworkClient::new(ProxyConfig::disabled());
        assert!(client.is_ok());
    }

    #[test]
    fn enabled_proxy_without_host_fails_closed() {
        let cfg = ProxyConfig {
            protocol: ProxyProtocol::Http,
            host: "   ".into(),
            port: 8080,
            username: None,
            password: None,
        };
        let err = build_client(&cfg).unwrap_err();
        assert!(matches!(err, CoreError::InvalidProxy(_)));
    }

    #[test]
    fn enabled_proxy_with_scheme_fails_closed() {
        let cfg = ProxyConfig {
            protocol: ProxyProtocol::Socks5,
            host: "socks5://127.0.0.1".into(),
            port: 1080,
            username: None,
            password: None,
        };
        assert!(build_client(&cfg).is_err());
    }

    #[test]
    fn ipv6_proxy_builds_cleanly() {
        let cfg = ProxyConfig {
            protocol: ProxyProtocol::Socks5,
            host: "::1".into(),
            port: 1080,
            username: None,
            password: None,
        };
        assert!(build_client(&cfg).is_ok());
    }

    #[test]
    fn debug_redacts_credentials() {
        let cfg = ProxyConfig {
            protocol: ProxyProtocol::Http,
            host: "proxy.example.com".into(),
            port: 8080,
            username: Some("alice".into()),
            password: Some("super-secret-password".into()),
        };
        let dbg = format!("{cfg:?}");
        assert!(!dbg.contains("super-secret-password"));
        assert!(!dbg.contains("alice"));
        assert!(dbg.contains("<redacted>"));
    }

    #[test]
    fn switching_proxy_updates_active_config() {
        let net = NetworkClient::new(ProxyConfig::disabled()).unwrap();
        let next = ProxyConfig {
            protocol: ProxyProtocol::Http,
            host: "127.0.0.1".into(),
            port: 8888,
            username: None,
            password: None,
        };
        net.set_global_proxy(next.clone()).unwrap();
        assert_eq!(net.current_proxy(), next);
    }

    #[tokio::test]
    async fn test_proxy_fails_closed_on_invalid_config() {
        let cfg = ProxyConfig {
            protocol: ProxyProtocol::Http,
            host: "".into(),
            port: 0,
            username: None,
            password: None,
        };
        let res = NetworkClient::test_proxy(&cfg, "https://example.invalid").await;
        assert!(!res.ok);
        assert!(res.status_code.is_none());
    }
}
