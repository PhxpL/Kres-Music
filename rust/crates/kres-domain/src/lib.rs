use async_trait::async_trait;
use serde::{Deserialize, Serialize};
use std::borrow::Cow;
use std::fmt;
use std::net::Ipv6Addr;
use thiserror::Error;

/// Unified error type across the KresMusic Rust core.
#[derive(Debug, Error, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub enum CoreError {
    #[error("Invalid proxy configuration: {0}")]
    InvalidProxy(String),
    #[error("Network error: {0}")]
    Network(String),
    #[error("Storage error: {0}")]
    Storage(String),
    #[error("Secret store error: {0}")]
    SecretStore(String),
    #[error("Not implemented yet: {0}")]
    NotImplemented(String),
}

/// Supported proxy transport protocols.
#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq, Default)]
pub enum ProxyProtocol {
    #[default]
    Off,
    Http,
    Socks5,
}

/// Proxy configuration. Credentials are intentionally redacted in `Debug`.
#[derive(Clone, Serialize, Deserialize, PartialEq, Eq, Default)]
pub struct ProxyConfig {
    pub protocol: ProxyProtocol,
    pub host: String,
    pub port: u16,
    pub username: Option<String>,
    pub password: Option<String>,
}

impl ProxyConfig {
    pub fn disabled() -> Self {
        Self::default()
    }

    /// Validates config strictly so an enabled proxy never silently bypasses.
    pub fn validate(&self) -> Result<(), CoreError> {
        if self.protocol == ProxyProtocol::Off {
            return Ok(());
        }
        let host = self.host.trim();
        if host.is_empty() {
            return Err(CoreError::InvalidProxy("Proxy host is required.".into()));
        }
        if host.contains("://")
            || host.contains('/')
            || host.contains('\\')
            || host.contains('@')
            || host.contains('?')
            || host.contains('#')
            || host.chars().any(char::is_whitespace)
        {
            return Err(CoreError::InvalidProxy(
                "Enter a bare hostname or IP without scheme, path, or credentials.".into(),
            ));
        }
        if host.contains(':') || host.contains('[') || host.contains(']') {
            let unbracketed = host
                .strip_prefix('[')
                .and_then(|s| s.strip_suffix(']'))
                .unwrap_or(host);
            if unbracketed.parse::<Ipv6Addr>().is_err() {
                return Err(CoreError::InvalidProxy(
                    "Enter a bare hostname or valid IP address without a port suffix.".into(),
                ));
            }
        }
        if self.port == 0 {
            return Err(CoreError::InvalidProxy("Proxy port must be between 1 and 65535.".into()));
        }
        Ok(())
    }

    /// Formats the host for URL authority insertion, wrapping bare IPv6 addresses in brackets.
    pub fn formatted_host(&self) -> Cow<'_, str> {
        let host = self.host.trim();
        if !host.starts_with('[') && host.parse::<Ipv6Addr>().is_ok() {
            Cow::Owned(format!("[{host}]"))
        } else {
            Cow::Borrowed(host)
        }
    }

    /// Safe display summary without credentials.
    pub fn redacted_endpoint(&self) -> String {
        match self.protocol {
            ProxyProtocol::Off => "Direct".into(),
            ProxyProtocol::Http => format!("http://{}:{}", self.formatted_host(), self.port),
            ProxyProtocol::Socks5 => format!("socks5h://{}:{}", self.formatted_host(), self.port),
        }
    }
}

impl fmt::Debug for ProxyConfig {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("ProxyConfig")
            .field("protocol", &self.protocol)
            .field("host", &self.host)
            .field("port", &self.port)
            .field("username", &self.username.as_deref().map(|_| "<redacted>"))
            .field("password", &self.password.as_deref().map(|_| "<redacted>"))
            .finish()
    }
}

/// Result of a proxy connectivity probe.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct ProxyTestResult {
    pub ok: bool,
    pub endpoint: String,
    pub latency_ms: u64,
    pub status_code: Option<u16>,
    pub message: String,
}

/// Core track source enum unifying YouTube Music, offline downloads, and local files.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub enum TrackSource {
    YouTube { video_id: String },
    Downloaded { video_id: String, local_path: String },
    LocalFile { file_path: String },
}

/// Platform-agnostic secret storage (backed by macOS Keychain in the Swift shell).
pub trait SecretStore: Send + Sync {
    fn get(&self, key: &str) -> Result<Option<String>, CoreError>;
    fn set(&self, key: &str, value: &str) -> Result<(), CoreError>;
    fn delete(&self, key: &str) -> Result<(), CoreError>;
}

/// Clean-room extension traits for M1–M5 and Phase 2 features.
#[async_trait]
pub trait LyricsProvider: Send + Sync {
    fn name(&self) -> &'static str;
}

#[async_trait]
pub trait TranslationProvider: Send + Sync {
    fn name(&self) -> &'static str;
}

#[async_trait]
pub trait CanvasProvider: Send + Sync {
    fn name(&self) -> &'static str;
}

#[async_trait]
pub trait MediaSource: Send + Sync {
    fn name(&self) -> &'static str;
}

pub trait AudioEffectNode: Send + Sync {
    fn name(&self) -> &'static str;
}

pub trait AudioOutputBackend: Send + Sync {
    fn name(&self) -> &'static str;
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn validates_and_formats_ipv6_proxy_hosts() {
        let bare = ProxyConfig {
            protocol: ProxyProtocol::Socks5,
            host: "::1".into(),
            port: 1080,
            username: None,
            password: None,
        };
        assert!(bare.validate().is_ok());
        assert_eq!(bare.redacted_endpoint(), "socks5h://[::1]:1080");

        let bracketed = ProxyConfig {
            protocol: ProxyProtocol::Http,
            host: "[::1]".into(),
            port: 8080,
            username: None,
            password: None,
        };
        assert!(bracketed.validate().is_ok());
        assert_eq!(bracketed.redacted_endpoint(), "http://[::1]:8080");
    }

    #[test]
    fn rejects_host_with_port_or_url_delimiters() {
        for bad in ["127.0.0.1:8080", "proxy.local?foo=1", "proxy.local#frag", "bad\\host"] {
            let cfg = ProxyConfig {
                protocol: ProxyProtocol::Http,
                host: bad.into(),
                port: 8080,
                username: None,
                password: None,
            };
            assert!(matches!(cfg.validate(), Err(CoreError::InvalidProxy(_))), "should reject {bad}");
        }
    }
}
