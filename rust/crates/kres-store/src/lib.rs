use kres_domain::{CoreError, ProxyConfig, ProxyProtocol};
use rusqlite::{Connection, OpenFlags, OptionalExtension, params};
use serde::Serialize;
use std::collections::HashMap;
use std::path::Path;
use std::sync::{Mutex, MutexGuard};
use std::time::{SystemTime, UNIX_EPOCH};

const LATEST_SCHEMA_VERSION: i64 = 3;

const UPSERT_LOCAL_TRACK_SQL: &str =
    "INSERT INTO local_tracks (id, folder_id, file_path, mtime, title, artist, album, duration_ms, codec, sample_rate, bit_depth, artwork_hash)
     VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12)
     ON CONFLICT(file_path) DO UPDATE SET
       mtime = excluded.mtime,
       title = excluded.title,
       artist = excluded.artist,
       album = excluded.album,
       duration_ms = excluded.duration_ms,
       codec = excluded.codec,
       sample_rate = excluded.sample_rate,
       bit_depth = excluded.bit_depth,
       artwork_hash = excluded.artwork_hash";

#[derive(Serialize)]
struct NonSecretProxyConfig<'a> {
    protocol: ProxyProtocol,
    host: &'a str,
    port: u16,
    username: Option<&'a str>,
    password: Option<&'a str>,
}

/// Thread-safe embedded SQLite store (WAL mode, versioned migrations, dedicated read connection).
pub struct KresStore {
    conn: Mutex<Connection>,
    read_conn: Option<Mutex<Connection>>,
}

impl KresStore {
    /// Opens (or creates) the SQLite database at `path` and runs pending migrations.
    pub fn open(path: impl AsRef<Path>) -> Result<Self, CoreError> {
        let path = path.as_ref();
        if let Some(parent) = path.parent().filter(|p| !p.as_os_str().is_empty()) {
            std::fs::create_dir_all(parent)
                .map_err(|e| CoreError::Storage(format!("Failed to create DB directory: {e}")))?;
            #[cfg(unix)]
            {
                use std::os::unix::fs::PermissionsExt;
                let _ = std::fs::set_permissions(parent, std::fs::Permissions::from_mode(0o700));
            }
        }
        #[cfg(unix)]
        {
            use std::os::unix::fs::OpenOptionsExt;
            let _ = std::fs::OpenOptions::new()
                .write(true)
                .create_new(true)
                .mode(0o600)
                .open(path);
        }
        let conn = Connection::open(path)
            .map_err(|e| CoreError::Storage(format!("Failed to open SQLite DB: {e}")))?;
        #[cfg(unix)]
        {
            use std::os::unix::fs::PermissionsExt;
            let _ = std::fs::set_permissions(path, std::fs::Permissions::from_mode(0o600));
        }
        let mut store = Self::init(conn)?;

        // Open a dedicated read-only connection so WAL readers never block behind write transactions.
        let ro_flags = OpenFlags::SQLITE_OPEN_READ_ONLY | OpenFlags::SQLITE_OPEN_NO_MUTEX;
        if let Ok(ro) = Connection::open_with_flags(path, ro_flags) {
            let _ = ro.execute_batch(
                "PRAGMA busy_timeout = 5000;
                 PRAGMA temp_store = MEMORY;
                 PRAGMA cache_size = -16000;
                 PRAGMA mmap_size = 67108864;",
            );
            store.read_conn = Some(Mutex::new(ro));
        }

        #[cfg(unix)]
        restrict_sidecar_permissions(path);

        Ok(store)
    }

    /// Creates an in-memory database (used in unit tests).
    pub fn open_in_memory() -> Result<Self, CoreError> {
        let conn = Connection::open_in_memory()
            .map_err(|e| CoreError::Storage(format!("Failed to open in-memory DB: {e}")))?;
        Self::init(conn)
    }

    fn init(mut conn: Connection) -> Result<Self, CoreError> {
        conn.execute_batch(
            "PRAGMA journal_mode = WAL;
             PRAGMA synchronous = NORMAL;
             PRAGMA foreign_keys = ON;
             PRAGMA busy_timeout = 5000;
             PRAGMA temp_store = MEMORY;
             PRAGMA cache_size = -16000;
             PRAGMA mmap_size = 67108864;",
        )
        .map_err(|e| CoreError::Storage(format!("Failed to configure SQLite PRAGMAs: {e}")))?;

        Self::migrate(&mut conn)?;
        Ok(Self {
            conn: Mutex::new(conn),
            read_conn: None,
        })
    }

    fn lock_conn(&self) -> Result<MutexGuard<'_, Connection>, CoreError> {
        self.conn
            .lock()
            .map_err(|_| CoreError::Storage("SQLite connection mutex poisoned".into()))
    }

    fn lock_read_conn(&self) -> Result<MutexGuard<'_, Connection>, CoreError> {
        if let Some(ref ro) = self.read_conn {
            ro.lock()
                .map_err(|_| CoreError::Storage("SQLite read connection mutex poisoned".into()))
        } else {
            self.lock_conn()
        }
    }

    pub fn schema_version(&self) -> Result<i64, CoreError> {
        let conn = self.lock_read_conn()?;
        let version: Option<i64> = conn
            .query_row("SELECT MAX(version) FROM schema_migrations", [], |r| {
                r.get(0)
            })
            .optional()
            .map_err(|e| CoreError::Storage(e.to_string()))?
            .flatten();
        Ok(version.unwrap_or(0))
    }

    fn migrate(conn: &mut Connection) -> Result<(), CoreError> {
        conn.execute_batch(
            "CREATE TABLE IF NOT EXISTS schema_migrations (
                version INTEGER PRIMARY KEY,
                applied_at INTEGER NOT NULL
            );",
        )
        .map_err(|e| CoreError::Storage(e.to_string()))?;

        let current: i64 = conn
            .query_row(
                "SELECT COALESCE(MAX(version), 0) FROM schema_migrations",
                [],
                |r| r.get(0),
            )
            .map_err(|e| CoreError::Storage(e.to_string()))?;

        if current < 1 {
            let tx = conn
                .transaction()
                .map_err(|e| CoreError::Storage(format!("Failed to start migration v1 tx: {e}")))?;
            tx.execute_batch(
                "CREATE TABLE IF NOT EXISTS downloads (
                    track_id TEXT PRIMARY KEY,
                    title TEXT NOT NULL,
                    artists_json TEXT NOT NULL,
                    album TEXT,
                    file_path TEXT NOT NULL,
                    codec TEXT,
                    bitrate_kbps INTEGER,
                    size_bytes INTEGER NOT NULL DEFAULT 0,
                    status TEXT NOT NULL,
                    downloaded_at INTEGER NOT NULL
                );
                CREATE TABLE IF NOT EXISTS watched_folders (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    path TEXT NOT NULL UNIQUE,
                    bookmark_data BLOB,
                    last_scan_at INTEGER
                );
                CREATE TABLE IF NOT EXISTS local_tracks (
                    id TEXT PRIMARY KEY,
                    folder_id INTEGER NOT NULL REFERENCES watched_folders(id) ON DELETE CASCADE,
                    file_path TEXT NOT NULL UNIQUE,
                    mtime INTEGER NOT NULL,
                    title TEXT NOT NULL,
                    artist TEXT,
                    album TEXT,
                    duration_ms INTEGER,
                    codec TEXT,
                    sample_rate INTEGER,
                    bit_depth INTEGER,
                    artwork_hash TEXT
                );
                CREATE TABLE IF NOT EXISTS play_events (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    track_id TEXT NOT NULL,
                    source TEXT NOT NULL,
                    title TEXT NOT NULL,
                    artist TEXT,
                    album TEXT,
                    started_at INTEGER NOT NULL,
                    listened_ms INTEGER NOT NULL,
                    completed INTEGER NOT NULL DEFAULT 0
                );
                CREATE INDEX IF NOT EXISTS idx_play_events_started_at ON play_events(started_at);
                CREATE TABLE IF NOT EXISTS lyrics_cache (
                    cache_key TEXT PRIMARY KEY,
                    provider TEXT NOT NULL,
                    format TEXT NOT NULL,
                    payload TEXT NOT NULL,
                    fetched_at INTEGER NOT NULL
                );
                CREATE TABLE IF NOT EXISTS lyrics_translations (
                    cache_key TEXT NOT NULL,
                    target_lang TEXT NOT NULL,
                    source_lang TEXT NOT NULL,
                    payload TEXT NOT NULL,
                    translated_at INTEGER NOT NULL,
                    PRIMARY KEY (cache_key, target_lang)
                );
                CREATE TABLE IF NOT EXISTS canvas_cache (
                    track_key TEXT PRIMARY KEY,
                    provider TEXT NOT NULL,
                    local_path TEXT NOT NULL,
                    updated_at INTEGER NOT NULL
                );
                CREATE TABLE IF NOT EXISTS app_settings (
                    key TEXT PRIMARY KEY,
                    value_json TEXT NOT NULL
                );",
            )
            .map_err(|e| CoreError::Storage(format!("Migration v1 failed: {e}")))?;

            tx.execute(
                "INSERT INTO schema_migrations (version, applied_at) VALUES (?1, ?2)",
                params![1_i64, now_unix()],
            )
            .map_err(|e| CoreError::Storage(e.to_string()))?;

            tx.commit()
                .map_err(|e| CoreError::Storage(format!("Failed to commit migration v1: {e}")))?;
        }

        if current < 2 {
            let tx = conn
                .transaction()
                .map_err(|e| CoreError::Storage(format!("Failed to start migration v2 tx: {e}")))?;
            tx.execute_batch(
                "CREATE INDEX IF NOT EXISTS idx_local_tracks_folder_id ON local_tracks(folder_id);
                 CREATE INDEX IF NOT EXISTS idx_local_tracks_title_nocase ON local_tracks(title COLLATE NOCASE);
                 CREATE INDEX IF NOT EXISTS idx_downloads_downloaded_at ON downloads(downloaded_at DESC);
                 CREATE INDEX IF NOT EXISTS idx_play_events_replay ON play_events(started_at DESC, track_id, title, artist, listened_ms);",
            )
            .map_err(|e| CoreError::Storage(format!("Migration v2 failed: {e}")))?;

            tx.execute(
                "INSERT INTO schema_migrations (version, applied_at) VALUES (?1, ?2)",
                params![2_i64, now_unix()],
            )
            .map_err(|e| CoreError::Storage(e.to_string()))?;

            tx.commit()
                .map_err(|e| CoreError::Storage(format!("Failed to commit migration v2: {e}")))?;
        }

        if current < 3 {
            let tx = conn
                .transaction()
                .map_err(|e| CoreError::Storage(format!("Failed to start migration v3 tx: {e}")))?;
            tx.execute_batch(
                "DROP INDEX IF EXISTS idx_play_events_started_at;
                 CREATE INDEX IF NOT EXISTS idx_lyrics_cache_fetched_at ON lyrics_cache(fetched_at);",
            )
            .map_err(|e| CoreError::Storage(format!("Migration v3 failed: {e}")))?;

            tx.execute(
                "INSERT INTO schema_migrations (version, applied_at) VALUES (?1, ?2)",
                params![LATEST_SCHEMA_VERSION, now_unix()],
            )
            .map_err(|e| CoreError::Storage(e.to_string()))?;

            tx.commit()
                .map_err(|e| CoreError::Storage(format!("Failed to commit migration v3: {e}")))?;
        }
        Ok(())
    }

    pub fn get_setting(&self, key: &str) -> Result<Option<String>, CoreError> {
        let conn = self.lock_read_conn()?;
        let mut stmt = conn
            .prepare_cached("SELECT value_json FROM app_settings WHERE key = ?1")
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        stmt.query_row(params![key], |r| r.get(0))
            .optional()
            .map_err(|e| CoreError::Storage(e.to_string()))
    }

    pub fn set_setting(&self, key: &str, value_json: &str) -> Result<(), CoreError> {
        let conn = self.lock_conn()?;
        let mut stmt = conn
            .prepare_cached(
                "INSERT INTO app_settings (key, value_json) VALUES (?1, ?2)
                 ON CONFLICT(key) DO UPDATE SET value_json = excluded.value_json",
            )
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        stmt.execute(params![key, value_json])
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        Ok(())
    }

    /// Persists non-secret proxy fields (`password` is stripped without cloning it).
    pub fn save_proxy_config_non_secret(&self, config: &ProxyConfig) -> Result<(), CoreError> {
        let sanitized = NonSecretProxyConfig {
            protocol: config.protocol,
            host: &config.host,
            port: config.port,
            username: config.username.as_deref(),
            password: None,
        };
        let json = serde_json::to_string(&sanitized)
            .map_err(|e| CoreError::Storage(format!("Failed to serialize proxy config: {e}")))?;
        self.set_setting("network.proxy", &json)
    }

    pub fn load_proxy_config_non_secret(&self) -> Result<ProxyConfig, CoreError> {
        match self.get_setting("network.proxy")? {
            Some(json) => serde_json::from_str(&json)
                .map_err(|e| CoreError::Storage(format!("Failed to parse proxy config: {e}"))),
            None => Ok(ProxyConfig::disabled()),
        }
    }

    pub fn upsert_download(&self, rec: &DownloadRecord) -> Result<(), CoreError> {
        let conn = self.lock_conn()?;
        let mut stmt = conn
            .prepare_cached(
                "INSERT INTO downloads (track_id, title, artists_json, album, file_path, codec, bitrate_kbps, size_bytes, status, downloaded_at)
                 VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10)
                 ON CONFLICT(track_id) DO UPDATE SET
                   title = excluded.title,
                   artists_json = excluded.artists_json,
                   album = excluded.album,
                   file_path = excluded.file_path,
                   codec = excluded.codec,
                   bitrate_kbps = excluded.bitrate_kbps,
                   size_bytes = excluded.size_bytes,
                   status = excluded.status,
                   downloaded_at = excluded.downloaded_at",
            )
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        stmt.execute(params![
            rec.track_id,
            rec.title,
            rec.artists_json,
            rec.album,
            rec.file_path,
            rec.codec,
            rec.bitrate_kbps,
            saturating_i64(rec.size_bytes),
            rec.status,
            rec.downloaded_at
        ])
        .map_err(|e| CoreError::Storage(e.to_string()))?;
        Ok(())
    }

    pub fn list_downloads(&self) -> Result<Vec<DownloadRecord>, CoreError> {
        let conn = self.lock_read_conn()?;
        let mut stmt = conn
            .prepare_cached(
                "SELECT track_id, title, artists_json, album, file_path, codec, bitrate_kbps, size_bytes, status, downloaded_at
                 FROM downloads ORDER BY downloaded_at DESC",
            )
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        let rows = stmt
            .query_map([], |r| {
                Ok(DownloadRecord {
                    track_id: r.get(0)?,
                    title: r.get(1)?,
                    artists_json: r.get(2)?,
                    album: r.get(3)?,
                    file_path: r.get(4)?,
                    codec: r.get(5)?,
                    bitrate_kbps: r.get(6)?,
                    size_bytes: r.get::<_, i64>(7)?.max(0) as u64,
                    status: r.get(8)?,
                    downloaded_at: r.get(9)?,
                })
            })
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        rows.collect::<Result<Vec<_>, _>>()
            .map_err(|e| CoreError::Storage(e.to_string()))
    }

    /// Removes a download record and returns its `file_path` (if it existed) so callers can clean up disk storage.
    pub fn delete_download(&self, track_id: &str) -> Result<Option<String>, CoreError> {
        let conn = self.lock_conn()?;
        let mut stmt = conn
            .prepare_cached("DELETE FROM downloads WHERE track_id = ?1 RETURNING file_path")
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        stmt.query_row(params![track_id], |r| r.get(0))
            .optional()
            .map_err(|e| CoreError::Storage(e.to_string()))
    }

    pub fn add_watched_folder(&self, path: &str) -> Result<i64, CoreError> {
        let conn = self.lock_conn()?;
        let mut stmt = conn
            .prepare_cached(
                "INSERT INTO watched_folders (path, last_scan_at) VALUES (?1, ?2)
                 ON CONFLICT(path) DO UPDATE SET last_scan_at = excluded.last_scan_at
                 RETURNING id",
            )
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        stmt.query_row(params![path, now_unix()], |r| r.get(0))
            .map_err(|e| CoreError::Storage(e.to_string()))
    }

    pub fn remove_watched_folder(&self, path: &str) -> Result<(), CoreError> {
        let conn = self.lock_conn()?;
        let mut stmt = conn
            .prepare_cached("DELETE FROM watched_folders WHERE path = ?1")
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        stmt.execute(params![path])
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        Ok(())
    }

    pub fn list_watched_folders(&self) -> Result<Vec<String>, CoreError> {
        let conn = self.lock_read_conn()?;
        let mut stmt = conn
            .prepare_cached("SELECT path FROM watched_folders ORDER BY path ASC")
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        let rows = stmt
            .query_map([], |r| r.get(0))
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        rows.collect::<Result<Vec<_>, _>>()
            .map_err(|e| CoreError::Storage(e.to_string()))
    }

    pub fn upsert_local_track(&self, rec: &LocalTrackRecord) -> Result<(), CoreError> {
        let conn = self.lock_conn()?;
        let mut stmt = conn
            .prepare_cached(UPSERT_LOCAL_TRACK_SQL)
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        stmt.execute(params![
            rec.id,
            rec.folder_id,
            rec.file_path,
            rec.mtime,
            rec.title,
            rec.artist,
            rec.album,
            rec.duration_ms.map(saturating_i64),
            rec.codec,
            rec.sample_rate.map(i64::from),
            rec.bit_depth.map(i64::from),
            rec.artwork_hash
        ])
        .map_err(|e| CoreError::Storage(e.to_string()))?;
        Ok(())
    }

    /// Upserts a batch of local tracks inside a single SQLite transaction using one prepared statement.
    pub fn upsert_local_tracks_batch(&self, records: &[LocalTrackRecord]) -> Result<(), CoreError> {
        if records.is_empty() {
            return Ok(());
        }
        let mut conn = self.lock_conn()?;
        let tx = conn
            .transaction()
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        {
            let mut stmt = tx
                .prepare_cached(UPSERT_LOCAL_TRACK_SQL)
                .map_err(|e| CoreError::Storage(e.to_string()))?;
            for rec in records {
                stmt.execute(params![
                    rec.id,
                    rec.folder_id,
                    rec.file_path,
                    rec.mtime,
                    rec.title,
                    rec.artist,
                    rec.album,
                    rec.duration_ms.map(saturating_i64),
                    rec.codec,
                    rec.sample_rate.map(i64::from),
                    rec.bit_depth.map(i64::from),
                    rec.artwork_hash
                ])
                .map_err(|e| CoreError::Storage(e.to_string()))?;
            }
        }
        tx.commit().map_err(|e| CoreError::Storage(e.to_string()))?;
        Ok(())
    }

    pub fn list_local_tracks(&self) -> Result<Vec<LocalTrackRecord>, CoreError> {
        let conn = self.lock_read_conn()?;
        let mut stmt = conn
            .prepare_cached(
                "SELECT id, folder_id, file_path, mtime, title, artist, album, duration_ms, codec, sample_rate, bit_depth, artwork_hash
                 FROM local_tracks ORDER BY title COLLATE NOCASE ASC",
            )
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        let rows = stmt
            .query_map([], |r| {
                Ok(LocalTrackRecord {
                    id: r.get(0)?,
                    folder_id: r.get(1)?,
                    file_path: r.get(2)?,
                    mtime: r.get(3)?,
                    title: r.get(4)?,
                    artist: r.get(5)?,
                    album: r.get(6)?,
                    duration_ms: r.get::<_, Option<i64>>(7)?.map(|v| v.max(0) as u64),
                    codec: r.get(8)?,
                    sample_rate: r
                        .get::<_, Option<i64>>(9)?
                        .map(|v| v.clamp(0, i64::from(u32::MAX)) as u32),
                    bit_depth: r
                        .get::<_, Option<i64>>(10)?
                        .map(|v| v.clamp(0, i64::from(u16::MAX)) as u16),
                    artwork_hash: r.get(11)?,
                })
            })
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        rows.collect::<Result<Vec<_>, _>>()
            .map_err(|e| CoreError::Storage(e.to_string()))
    }

    /// Loads `(file_path, mtime)` for all tracks under `folder_id` so rescans can skip unchanged files.
    pub fn list_local_track_mtimes(
        &self,
        folder_id: i64,
    ) -> Result<HashMap<String, i64>, CoreError> {
        let conn = self.lock_read_conn()?;
        let mut stmt = conn
            .prepare_cached("SELECT file_path, mtime FROM local_tracks WHERE folder_id = ?1")
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        let mut rows = stmt
            .query(params![folder_id])
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        let mut out = HashMap::new();
        while let Some(row) = rows.next().map_err(|e| CoreError::Storage(e.to_string()))? {
            let path: String = row.get(0).map_err(|e| CoreError::Storage(e.to_string()))?;
            let mtime: i64 = row.get(1).map_err(|e| CoreError::Storage(e.to_string()))?;
            out.insert(path, mtime);
        }
        Ok(out)
    }

    /// Deletes removed local tracks for `folder_id` inside a single transaction.
    pub fn delete_local_tracks_by_paths(
        &self,
        folder_id: i64,
        paths: &[String],
    ) -> Result<(), CoreError> {
        if paths.is_empty() {
            return Ok(());
        }
        let mut conn = self.lock_conn()?;
        let tx = conn
            .transaction()
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        {
            let mut stmt = tx
                .prepare_cached("DELETE FROM local_tracks WHERE folder_id = ?1 AND file_path = ?2")
                .map_err(|e| CoreError::Storage(e.to_string()))?;
            for path in paths {
                stmt.execute(params![folder_id, path])
                    .map_err(|e| CoreError::Storage(e.to_string()))?;
            }
        }
        tx.commit().map_err(|e| CoreError::Storage(e.to_string()))?;
        Ok(())
    }

    pub fn insert_play_event(&self, ev: &PlayEventRecord) -> Result<(), CoreError> {
        let conn = self.lock_conn()?;
        let mut stmt = conn
            .prepare_cached(
                "INSERT INTO play_events (track_id, source, title, artist, album, started_at, listened_ms, completed)
                 VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8)",
            )
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        stmt.execute(params![
            ev.track_id,
            ev.source,
            ev.title,
            ev.artist,
            ev.album,
            ev.started_at,
            saturating_i64(ev.listened_ms),
            if ev.completed { 1 } else { 0 }
        ])
        .map_err(|e| CoreError::Storage(e.to_string()))?;
        Ok(())
    }

    /// Forgets the whole listening history. A plain delete leaves the names readable in the
    /// database and its log, so the freed space is overwritten and the log emptied.
    pub fn clear_play_events(&self) -> Result<(), CoreError> {
        let conn = self.lock_conn()?;
        conn.execute_batch(
            "PRAGMA secure_delete = ON;
             DELETE FROM play_events;
             PRAGMA wal_checkpoint(TRUNCATE);
             PRAGMA secure_delete = OFF;",
        )
        .map_err(|e| CoreError::Storage(e.to_string()))
    }

    /// Streams play events since `since_unix` (newest first) without materializing `Vec<PlayEventRecord>`.
    /// Borrowed `&str` slices come directly from SQLite's row buffer to avoid per-row heap allocations.
    pub fn for_each_play_event_since<F>(&self, since_unix: i64, mut f: F) -> Result<(), CoreError>
    where
        F: FnMut(&str, &str, Option<&str>, u64),
    {
        let conn = self.lock_read_conn()?;
        let mut stmt = conn
            .prepare_cached(
                "SELECT track_id, title, artist, listened_ms
                 FROM play_events WHERE started_at >= ?1 ORDER BY started_at DESC",
            )
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        let mut rows = stmt
            .query(params![since_unix])
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        while let Some(row) = rows.next().map_err(|e| CoreError::Storage(e.to_string()))? {
            let track_id = row
                .get_ref(0)
                .map_err(|e| CoreError::Storage(e.to_string()))?
                .as_str()
                .map_err(|e| CoreError::Storage(e.to_string()))?;
            let title = row
                .get_ref(1)
                .map_err(|e| CoreError::Storage(e.to_string()))?
                .as_str()
                .map_err(|e| CoreError::Storage(e.to_string()))?;
            let artist = row
                .get_ref(2)
                .map_err(|e| CoreError::Storage(e.to_string()))?
                .as_str_or_null()
                .map_err(|e| CoreError::Storage(e.to_string()))?;
            let listened_ms = row
                .get::<_, i64>(3)
                .map_err(|e| CoreError::Storage(e.to_string()))?
                .max(0) as u64;
            f(track_id, title, artist, listened_ms);
        }
        Ok(())
    }

    pub fn list_play_events_since(
        &self,
        since_unix: i64,
    ) -> Result<Vec<PlayEventRecord>, CoreError> {
        let conn = self.lock_read_conn()?;
        let mut stmt = conn
            .prepare_cached(
                "SELECT track_id, source, title, artist, album, started_at, listened_ms, completed
                 FROM play_events WHERE started_at >= ?1 ORDER BY started_at DESC",
            )
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        let rows = stmt
            .query_map(params![since_unix], |r| {
                Ok(PlayEventRecord {
                    track_id: r.get(0)?,
                    source: r.get(1)?,
                    title: r.get(2)?,
                    artist: r.get(3)?,
                    album: r.get(4)?,
                    started_at: r.get(5)?,
                    listened_ms: r.get::<_, i64>(6)?.max(0) as u64,
                    completed: r.get::<_, i64>(7)? != 0,
                })
            })
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        rows.collect::<Result<Vec<_>, _>>()
            .map_err(|e| CoreError::Storage(e.to_string()))
    }

    /// Reads cached lyrics if present and no older than `max_age_secs`.
    pub fn get_cached_lyrics(
        &self,
        cache_key: &str,
        max_age_secs: i64,
    ) -> Result<Option<CachedLyricsRecord>, CoreError> {
        let min_fetched_at = now_unix().saturating_sub(max_age_secs.max(0));
        let conn = self.lock_read_conn()?;
        let mut stmt = conn
            .prepare_cached(
                "SELECT cache_key, provider, format, payload, fetched_at
                 FROM lyrics_cache WHERE cache_key = ?1 AND fetched_at >= ?2",
            )
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        stmt.query_row(params![cache_key, min_fetched_at], |r| {
            Ok(CachedLyricsRecord {
                cache_key: r.get(0)?,
                provider: r.get(1)?,
                format: r.get(2)?,
                payload: r.get(3)?,
                fetched_at: r.get(4)?,
            })
        })
        .optional()
        .map_err(|e| CoreError::Storage(e.to_string()))
    }

    /// Inserts or replaces a cached lyrics entry in `lyrics_cache`.
    pub fn put_cached_lyrics(&self, rec: &CachedLyricsRecord) -> Result<(), CoreError> {
        let conn = self.lock_conn()?;
        let mut stmt = conn
            .prepare_cached(
                "INSERT INTO lyrics_cache (cache_key, provider, format, payload, fetched_at)
                 VALUES (?1, ?2, ?3, ?4, ?5)
                 ON CONFLICT(cache_key) DO UPDATE SET
                   provider = excluded.provider,
                   format = excluded.format,
                   payload = excluded.payload,
                   fetched_at = excluded.fetched_at",
            )
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        stmt.execute(params![
            rec.cache_key,
            rec.provider,
            rec.format,
            rec.payload,
            rec.fetched_at
        ])
        .map_err(|e| CoreError::Storage(e.to_string()))?;
        Ok(())
    }

    /// Deletes cached lyrics older than `max_age_secs` and returns the number of rows removed.
    pub fn prune_expired_lyrics(&self, max_age_secs: i64) -> Result<usize, CoreError> {
        let cutoff = now_unix().saturating_sub(max_age_secs.max(0));
        let conn = self.lock_conn()?;
        let mut stmt = conn
            .prepare_cached("DELETE FROM lyrics_cache WHERE fetched_at < ?1")
            .map_err(|e| CoreError::Storage(e.to_string()))?;
        stmt.execute(params![cutoff])
            .map_err(|e| CoreError::Storage(e.to_string()))
    }
}

impl Drop for KresStore {
    fn drop(&mut self) {
        if let Ok(conn) = self.conn.get_mut() {
            // Best-effort query planner maintenance before closing the database.
            let _ = conn.execute_batch("PRAGMA optimize;");
        }
    }
}

#[cfg(unix)]
fn restrict_sidecar_permissions(path: &Path) {
    use std::ffi::OsString;
    use std::os::unix::fs::PermissionsExt;

    for suffix in ["-wal", "-shm"] {
        let mut sidecar = OsString::from(path.as_os_str());
        sidecar.push(suffix);
        let sidecar_path = Path::new(&sidecar);
        if sidecar_path.exists() {
            let _ = std::fs::set_permissions(sidecar_path, std::fs::Permissions::from_mode(0o600));
        }
    }
}

fn saturating_i64(value: u64) -> i64 {
    i64::try_from(value).unwrap_or(i64::MAX)
}

#[derive(Debug, Clone, serde::Serialize, serde::Deserialize, PartialEq, Eq)]
pub struct DownloadRecord {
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

#[derive(Debug, Clone, serde::Serialize, serde::Deserialize, PartialEq, Eq)]
pub struct LocalTrackRecord {
    pub id: String,
    pub folder_id: i64,
    pub file_path: String,
    pub mtime: i64,
    pub title: String,
    pub artist: Option<String>,
    pub album: Option<String>,
    pub duration_ms: Option<u64>,
    pub codec: Option<String>,
    pub sample_rate: Option<u32>,
    pub bit_depth: Option<u16>,
    pub artwork_hash: Option<String>,
}

#[derive(Debug, Clone, serde::Serialize, serde::Deserialize, PartialEq, Eq)]
pub struct PlayEventRecord {
    pub track_id: String,
    pub source: String,
    pub title: String,
    pub artist: Option<String>,
    pub album: Option<String>,
    pub started_at: i64,
    pub listened_ms: u64,
    pub completed: bool,
}

#[derive(Debug, Clone, serde::Serialize, serde::Deserialize, PartialEq, Eq)]
pub struct CachedLyricsRecord {
    pub cache_key: String,
    pub provider: String,
    pub format: String,
    pub payload: String,
    pub fetched_at: i64,
}

pub fn now_unix_secs() -> i64 {
    now_unix()
}

fn now_unix() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs() as i64)
        .unwrap_or(0)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn migration_v1_creates_schema() {
        let store = KresStore::open_in_memory().unwrap();
        assert_eq!(store.schema_version().unwrap(), LATEST_SCHEMA_VERSION);
    }

    #[test]
    fn proxy_config_strips_password_on_sqlite_save() {
        let store = KresStore::open_in_memory().unwrap();
        let cfg = ProxyConfig {
            protocol: ProxyProtocol::Socks5,
            host: "127.0.0.1".into(),
            port: 1080,
            username: Some("user".into()),
            password: Some("do-not-persist-in-sqlite".into()),
        };
        store.save_proxy_config_non_secret(&cfg).unwrap();
        let raw = store.get_setting("network.proxy").unwrap().unwrap();
        assert!(!raw.contains("do-not-persist-in-sqlite"));

        let loaded = store.load_proxy_config_non_secret().unwrap();
        assert_eq!(loaded.protocol, ProxyProtocol::Socks5);
        assert_eq!(loaded.host, "127.0.0.1");
        assert_eq!(loaded.port, 1080);
        assert_eq!(loaded.password, None);
    }

    #[test]
    fn delete_download_returns_removed_file_path() {
        let store = KresStore::open_in_memory().unwrap();
        store
            .upsert_download(&DownloadRecord {
                track_id: "vid1".into(),
                title: "Track".into(),
                artists_json: "[]".into(),
                album: None,
                file_path: "/tmp/vid1.m4a".into(),
                codec: Some("aac".into()),
                bitrate_kbps: Some(256),
                size_bytes: 1024,
                status: "completed".into(),
                downloaded_at: 100,
            })
            .unwrap();
        assert_eq!(
            store.delete_download("vid1").unwrap().as_deref(),
            Some("/tmp/vid1.m4a")
        );
        assert_eq!(store.delete_download("vid1").unwrap(), None);
    }

    #[test]
    fn clearing_play_events_leaves_no_trace_in_the_files() {
        let dir = std::env::temp_dir().join(format!("kres-clear-{}", std::process::id()));
        let path = dir.join("history.db");
        let store = KresStore::open(&path).unwrap();
        for n in 0..200 {
            store
                .insert_play_event(&PlayEventRecord {
                    track_id: format!("t{n}"),
                    source: "yt".into(),
                    title: "UnmistakableSongName".into(),
                    artist: None,
                    album: None,
                    started_at: n,
                    listened_ms: 45_000,
                    completed: true,
                })
                .unwrap();
        }
        assert_eq!(store.list_play_events_since(0).unwrap().len(), 200);

        store.clear_play_events().unwrap();

        assert!(store.list_play_events_since(0).unwrap().is_empty());
        for file in std::fs::read_dir(&dir).unwrap() {
            let bytes = std::fs::read(file.unwrap().path()).unwrap();
            assert!(!bytes.windows(20).any(|w| w == b"UnmistakableSongName"));
        }
        drop(store);
        std::fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn batch_local_track_upsert_and_streaming_play_events() {
        let store = KresStore::open_in_memory().unwrap();
        let folder_id = store.add_watched_folder("/music").unwrap();
        let same_id = store.add_watched_folder("/music").unwrap();
        assert_eq!(folder_id, same_id);

        store
            .upsert_local_tracks_batch(&[
                LocalTrackRecord {
                    id: "local:1".into(),
                    folder_id,
                    file_path: "/music/b.flac".into(),
                    mtime: 10,
                    title: "Beta".into(),
                    artist: Some("Artist".into()),
                    album: None,
                    duration_ms: Some(1000),
                    codec: Some("flac".into()),
                    sample_rate: Some(44100),
                    bit_depth: Some(16),
                    artwork_hash: None,
                },
                LocalTrackRecord {
                    id: "local:2".into(),
                    folder_id,
                    file_path: "/music/a.flac".into(),
                    mtime: 20,
                    title: "Alpha".into(),
                    artist: Some("Artist".into()),
                    album: None,
                    duration_ms: Some(2000),
                    codec: Some("flac".into()),
                    sample_rate: Some(96000),
                    bit_depth: Some(24),
                    artwork_hash: None,
                },
            ])
            .unwrap();
        let tracks = store.list_local_tracks().unwrap();
        assert_eq!(tracks.len(), 2);
        assert_eq!(tracks[0].title, "Alpha");
        assert_eq!(tracks[1].title, "Beta");

        store
            .insert_play_event(&PlayEventRecord {
                track_id: "t1".into(),
                source: "yt".into(),
                title: "Song".into(),
                artist: Some("Art".into()),
                album: None,
                started_at: 500,
                listened_ms: 45_000,
                completed: true,
            })
            .unwrap();
        let mut seen = Vec::new();
        store
            .for_each_play_event_since(0, |id, title, artist, ms| {
                seen.push((
                    id.to_string(),
                    title.to_string(),
                    artist.map(str::to_string),
                    ms,
                ));
            })
            .unwrap();
        assert_eq!(seen.len(), 1);
        assert_eq!(
            seen[0],
            ("t1".into(), "Song".into(), Some("Art".into()), 45_000)
        );
    }

    #[test]
    fn lyrics_cache_roundtrip_upsert_ttl_and_prune() {
        let store = KresStore::open_in_memory().unwrap();
        let now = now_unix_secs();

        let fresh = CachedLyricsRecord {
            cache_key: "track:fresh".into(),
            provider: "lrc.red".into(),
            format: "ttml".into(),
            payload: "<tt/>".into(),
            fetched_at: now,
        };
        let expired = CachedLyricsRecord {
            cache_key: "track:old".into(),
            provider: "LRCLIB".into(),
            format: "lrc".into(),
            payload: "[00:01.00]old".into(),
            fetched_at: now - 7_200,
        };

        store.put_cached_lyrics(&fresh).unwrap();
        store.put_cached_lyrics(&expired).unwrap();

        assert_eq!(
            store.get_cached_lyrics("track:fresh", 3_600).unwrap(),
            Some(fresh.clone())
        );
        assert_eq!(store.get_cached_lyrics("track:old", 3_600).unwrap(), None);
        assert_eq!(
            store.get_cached_lyrics("track:missing", 3_600).unwrap(),
            None
        );

        // Overwrite existing entry via upsert.
        let updated = CachedLyricsRecord {
            provider: "BetterLyrics".into(),
            payload: "<tt>updated</tt>".into(),
            ..fresh
        };
        store.put_cached_lyrics(&updated).unwrap();
        assert_eq!(
            store.get_cached_lyrics("track:fresh", 3_600).unwrap(),
            Some(updated.clone())
        );

        // Prune removes only the expired entry.
        assert_eq!(store.prune_expired_lyrics(3_600).unwrap(), 1);
        assert_eq!(store.get_cached_lyrics("track:old", 86_400).unwrap(), None);
        assert_eq!(
            store.get_cached_lyrics("track:fresh", 3_600).unwrap(),
            Some(updated)
        );
    }

    #[cfg(unix)]
    #[test]
    fn open_enforces_owner_only_permissions_on_dir_and_db() {
        use std::os::unix::fs::PermissionsExt;
        let dir = std::env::temp_dir().join(format!("kres-perms-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        let db_path = dir.join("store.db");

        let store = KresStore::open(&db_path).unwrap();
        let dir_mode = std::fs::metadata(&dir).unwrap().permissions().mode() & 0o777;
        let file_mode = std::fs::metadata(&db_path).unwrap().permissions().mode() & 0o777;
        assert_eq!(dir_mode, 0o700);
        assert_eq!(file_mode, 0o600);

        for suffix in ["-wal", "-shm"] {
            let mut sidecar = std::ffi::OsString::from(db_path.as_os_str());
            sidecar.push(suffix);
            let sidecar_path = Path::new(&sidecar);
            if sidecar_path.exists() {
                let mode = std::fs::metadata(sidecar_path)
                    .unwrap()
                    .permissions()
                    .mode()
                    & 0o777;
                assert_eq!(mode, 0o600, "sidecar {suffix} must be 0o600");
            }
        }

        drop(store);
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn migration_v3_updates_indexes() {
        let store = KresStore::open_in_memory().unwrap();
        assert_eq!(store.schema_version().unwrap(), 3);

        let conn = store.lock_read_conn().unwrap();
        let dropped: Option<String> = conn
            .query_row(
                "SELECT name FROM sqlite_master WHERE type = 'index' AND name = 'idx_play_events_started_at'",
                [],
                |r| r.get(0),
            )
            .optional()
            .unwrap();
        assert_eq!(dropped, None);

        let created: Option<String> = conn
            .query_row(
                "SELECT name FROM sqlite_master WHERE type = 'index' AND name = 'idx_lyrics_cache_fetched_at'",
                [],
                |r| r.get(0),
            )
            .optional()
            .unwrap();
        assert_eq!(created.as_deref(), Some("idx_lyrics_cache_fetched_at"));
    }
}
