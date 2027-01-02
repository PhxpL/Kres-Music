pub mod tags;

use kres_domain::CoreError;
use kres_net::NetworkClient;
use kres_store::{DownloadRecord, KresStore, LocalTrackRecord, now_unix_secs};
use std::path::{Path, PathBuf};
use std::time::Duration;
use tokio::io::{AsyncWriteExt, BufWriter};

const SUPPORTED_EXTENSIONS: &[&str] = &["flac", "alac", "m4a", "mp3", "ogg", "opus", "wav"];
const DOWNLOAD_TIMEOUT: Duration = Duration::from_secs(300);
const MAX_DOWNLOAD_BYTES: u64 = 512 * 1024 * 1024; // 512 MB safety ceiling per track

/// Parameters for downloading an audio track to disk and indexing it in SQLite.
#[derive(Debug, Clone, Copy)]
pub struct DownloadRequest<'a> {
    pub track_id: &'a str,
    pub title: &'a str,
    pub artists_json: &'a str,
    pub album: Option<&'a str>,
    pub stream_url: &'a str,
    pub extension: &'a str,
    pub codec: Option<&'a str>,
    pub bitrate_kbps: Option<u32>,
    pub dest_dir: &'a Path,
}

/// Offline download manager & local music library indexer (clean-room).
pub struct LibraryService;

impl LibraryService {
    /// Streams an audio track to `dest_dir/<track_id>.<ext>` via `kres-net` (proxy-aware),
    /// atomically renaming from a `.part` temp file, and records it in SQLite off the async worker pool.
    pub async fn download_track(
        net: &NetworkClient,
        store: &KresStore,
        req: &DownloadRequest<'_>,
    ) -> Result<DownloadRecord, CoreError> {
        if !req.stream_url.starts_with("https://") && !req.stream_url.starts_with("http://") {
            return Err(CoreError::Network(
                "Only http:// and https:// stream URLs are supported.".into(),
            ));
        }

        tokio::fs::create_dir_all(req.dest_dir)
            .await
            .map_err(|e| CoreError::Storage(format!("Failed to create downloads dir: {e}")))?;

        let safe_id = sanitize_filename(req.track_id);
        let safe_ext = sanitize_extension(req.extension);
        let file_path = req.dest_dir.join(format!("{safe_id}.{safe_ext}"));
        let part_path = req.dest_dir.join(format!("{safe_id}.{safe_ext}.part"));

        let mut resp = net
            .client()
            .get(req.stream_url)
            .timeout(DOWNLOAD_TIMEOUT)
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("Download failed: {e}")))?;

        if !resp.status().is_success() {
            return Err(CoreError::Network(format!(
                "Download returned HTTP {}",
                resp.status()
            )));
        }

        let file = tokio::fs::File::create(&part_path)
            .await
            .map_err(|e| CoreError::Storage(format!("Failed creating temp file: {e}")))?;
        let mut writer = BufWriter::with_capacity(64 * 1024, file);
        let mut size_bytes: u64 = 0;

        let write_result: Result<(), CoreError> =
            async {
                while let Some(chunk) = resp.chunk().await.map_err(|e| {
                    CoreError::Network(format!("Failed reading download stream: {e}"))
                })? {
                    size_bytes = size_bytes.saturating_add(chunk.len() as u64);
                    if size_bytes > MAX_DOWNLOAD_BYTES {
                        return Err(CoreError::Storage(format!(
                            "Download exceeded maximum allowed size ({MAX_DOWNLOAD_BYTES} bytes)"
                        )));
                    }
                    writer
                        .write_all(&chunk)
                        .await
                        .map_err(|e| CoreError::Storage(format!("Failed writing file: {e}")))?;
                }
                writer
                    .flush()
                    .await
                    .map_err(|e| CoreError::Storage(format!("Failed flushing file: {e}")))?;
                Ok(())
            }
            .await;

        drop(writer);
        if let Err(err) = write_result {
            let _ = tokio::fs::remove_file(&part_path).await;
            return Err(err);
        }

        if let Err(e) = tokio::fs::rename(&part_path, &file_path).await {
            let _ = tokio::fs::remove_file(&part_path).await;
            return Err(CoreError::Storage(format!(
                "Failed finalizing downloaded file: {e}"
            )));
        }

        let rec = DownloadRecord {
            track_id: req.track_id.to_string(),
            title: req.title.to_string(),
            artists_json: req.artists_json.to_string(),
            album: req.album.map(str::to_string),
            file_path: file_path.to_string_lossy().into_owned(),
            codec: req.codec.map(str::to_string),
            bitrate_kbps: req.bitrate_kbps,
            size_bytes,
            status: "completed".into(),
            downloaded_at: now_unix_secs(),
        };

        // Keep blocking SQLite + Mutex work off Tokio's async worker threads when multi-threaded.
        let upsert_res = match tokio::runtime::Handle::try_current() {
            Ok(h) if h.runtime_flavor() == tokio::runtime::RuntimeFlavor::MultiThread => {
                tokio::task::block_in_place(|| store.upsert_download(&rec))
            }
            _ => store.upsert_download(&rec),
        };
        if let Err(err) = upsert_res {
            let _ = tokio::fs::remove_file(&file_path).await;
            return Err(err);
        }
        Ok(rec)
    }

    /// Deletes a downloaded track record from SQLite and removes its backing file on disk (if present).
    pub fn delete_download(store: &KresStore, track_id: &str) -> Result<(), CoreError> {
        if let Some(file_path) = store.delete_download(track_id)? {
            match std::fs::remove_file(&file_path) {
                Ok(()) => {}
                Err(e) if e.kind() == std::io::ErrorKind::NotFound => {}
                Err(e) => {
                    return Err(CoreError::Storage(format!(
                        "Removed DB record but failed deleting file '{file_path}': {e}"
                    )));
                }
            }
        }
        Ok(())
    }

    /// Scans a local folder recursively (without following symlinks) for audio files,
    /// skipping unchanged files by `mtime`, upserting only new/modified tracks, and pruning deleted files.
    pub fn scan_local_folder(store: &KresStore, folder: &Path) -> Result<usize, CoreError> {
        if !folder.is_dir() {
            return Err(CoreError::Storage(format!(
                "Folder does not exist or is not a directory: {}",
                folder.display()
            )));
        }
        let folder_str = folder.to_string_lossy();
        let folder_id = store.add_watched_folder(&folder_str)?;
        let mut existing_mtimes = store.list_local_track_mtimes(folder_id)?;
        let mut files = Vec::new();
        collect_audio_files(folder, &mut files);

        let mut total_found = 0usize;
        let mut records = Vec::new();
        for path in files {
            let Some(raw_ext) = path.extension().and_then(|s| s.to_str()) else {
                continue;
            };
            total_found += 1;
            let mtime = std::fs::metadata(&path)
                .and_then(|m| m.modified())
                .ok()
                .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
                .map(|d| d.as_secs() as i64)
                .unwrap_or(0);
            let file_path = path.to_string_lossy();
            if let Some(prev_mtime) = existing_mtimes.remove(file_path.as_ref())
                && prev_mtime == mtime
            {
                continue;
            }
            let ext = raw_ext.to_ascii_lowercase();
            let (tag_title, tag_artist, tag_album, duration_ms) = match tags::read_basic_tags(&path)
            {
                Some(t) => (
                    t.title.filter(|s| !s.trim().is_empty()),
                    t.artist.filter(|s| !s.trim().is_empty()),
                    t.album.filter(|s| !s.trim().is_empty()),
                    (t.duration_secs.is_finite() && t.duration_secs > 0.0)
                        .then(|| (t.duration_secs * 1000.0).round() as u64)
                        .filter(|ms| *ms > 0),
                ),
                None => (None, None, None, None),
            };
            let title = tag_title.unwrap_or_else(|| {
                path.file_stem()
                    .and_then(|s| s.to_str())
                    .unwrap_or("Unknown Track")
                    .to_string()
            });
            let artist = tag_artist.or_else(|| {
                path.parent()
                    .and_then(|p| p.file_name())
                    .and_then(|s| s.to_str())
                    .map(str::to_string)
            });
            let album = tag_album;
            let file_path_owned = file_path.into_owned();
            let id = format!("local:{:x}", stable_hash(&file_path_owned));

            records.push(LocalTrackRecord {
                id,
                folder_id,
                file_path: file_path_owned,
                mtime,
                title,
                artist,
                album,
                duration_ms,
                codec: Some(ext),
                sample_rate: None,
                bit_depth: None,
                artwork_hash: None,
            });
        }

        if !records.is_empty() {
            store.upsert_local_tracks_batch(&records)?;
        }
        if !existing_mtimes.is_empty() {
            let stale: Vec<String> = existing_mtimes.into_keys().collect();
            store.delete_local_tracks_by_paths(folder_id, &stale)?;
        }
        Ok(total_found)
    }
}

/// Iterative directory walk using `entry.file_type()` (never follows symlink cycles, avoids extra `stat()`).
fn collect_audio_files(root: &Path, out: &mut Vec<PathBuf>) {
    let mut stack = vec![root.to_path_buf()];
    while let Some(dir) = stack.pop() {
        let Ok(entries) = std::fs::read_dir(&dir) else {
            continue;
        };
        for entry in entries.flatten() {
            let Ok(ft) = entry.file_type() else {
                continue;
            };
            if ft.is_symlink() {
                continue;
            }
            let path = entry.path();
            if ft.is_dir() {
                stack.push(path);
            } else if ft.is_file()
                && let Some(ext) = path.extension().and_then(|s| s.to_str())
                && is_supported_audio_ext(ext)
            {
                out.push(path);
            }
        }
    }
}

fn is_supported_audio_ext(ext: &str) -> bool {
    SUPPORTED_EXTENSIONS
        .iter()
        .any(|supported| supported.eq_ignore_ascii_case(ext))
}

fn sanitize_filename(name: &str) -> String {
    let mut clean = String::with_capacity(name.len().min(128));
    for c in name.chars().take(128) {
        clean.push(if c.is_ascii_alphanumeric() || c == '-' || c == '_' {
            c
        } else {
            '_'
        });
    }
    if clean.is_empty() {
        "track".into()
    } else {
        clean
    }
}

fn sanitize_extension(ext: &str) -> String {
    let trimmed = ext.trim_start_matches('.');
    let mut clean = String::with_capacity(trimmed.len());
    for c in trimmed.chars().filter(char::is_ascii_alphanumeric) {
        clean.push(c.to_ascii_lowercase());
    }
    if clean.is_empty() {
        "m4a".into()
    } else {
        clean
    }
}

fn stable_hash(input: &str) -> u64 {
    let mut hash: u64 = 0xcbf29ce484222325;
    for byte in input.bytes() {
        hash ^= byte as u64;
        hash = hash.wrapping_mul(0x100000001b3);
    }
    hash
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::atomic::{AtomicU64, Ordering};

    static TEST_SEQ: AtomicU64 = AtomicU64::new(0);

    fn unique_temp_dir(prefix: &str) -> PathBuf {
        let seq = TEST_SEQ.fetch_add(1, Ordering::Relaxed);
        std::env::temp_dir().join(format!("{prefix}_{}_{}", std::process::id(), seq))
    }

    #[test]
    fn scans_local_audio_files_into_sqlite() {
        let dir = unique_temp_dir("kres_lib_test");
        let artist_dir = dir.join("Radiohead");
        std::fs::create_dir_all(&artist_dir).unwrap();
        std::fs::write(artist_dir.join("Nude.FLAC"), b"fake").unwrap();
        std::fs::write(artist_dir.join("cover.jpg"), b"img").unwrap();

        let store = KresStore::open_in_memory().unwrap();
        let count = LibraryService::scan_local_folder(&store, &dir).unwrap();
        assert_eq!(count, 1);

        let tracks = store.list_local_tracks().unwrap();
        assert_eq!(tracks.len(), 1);
        assert_eq!(tracks[0].title, "Nude");
        assert_eq!(tracks[0].artist.as_deref(), Some("Radiohead"));
        assert_eq!(tracks[0].codec.as_deref(), Some("flac"));

        // Rescan with unchanged file skips writes and keeps track count
        assert_eq!(LibraryService::scan_local_folder(&store, &dir).unwrap(), 1);
        assert_eq!(store.list_local_tracks().unwrap().len(), 1);

        // Removing the file prunes it on rescan
        std::fs::remove_file(artist_dir.join("Nude.FLAC")).unwrap();
        assert_eq!(LibraryService::scan_local_folder(&store, &dir).unwrap(), 0);
        assert!(store.list_local_tracks().unwrap().is_empty());

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn scan_rejects_nonexistent_folder_without_polluting_watched_folders() {
        let missing = unique_temp_dir("kres_missing_folder");
        let store = KresStore::open_in_memory().unwrap();
        assert!(LibraryService::scan_local_folder(&store, &missing).is_err());
        assert!(store.list_watched_folders().unwrap().is_empty());
    }

    #[test]
    fn delete_download_removes_db_row_and_disk_file() {
        let dir = unique_temp_dir("kres_del_test");
        std::fs::create_dir_all(&dir).unwrap();
        let file = dir.join("vid1.m4a");
        std::fs::write(&file, b"audio-bytes").unwrap();

        let store = KresStore::open_in_memory().unwrap();
        store
            .upsert_download(&DownloadRecord {
                track_id: "vid1".into(),
                title: "Song".into(),
                artists_json: "[]".into(),
                album: None,
                file_path: file.to_string_lossy().into_owned(),
                codec: Some("aac".into()),
                bitrate_kbps: Some(256),
                size_bytes: 11,
                status: "completed".into(),
                downloaded_at: now_unix_secs(),
            })
            .unwrap();

        LibraryService::delete_download(&store, "vid1").unwrap();
        assert!(!file.exists());
        assert!(store.list_downloads().unwrap().is_empty());

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn sanitizes_download_extensions_against_path_traversal() {
        assert_eq!(sanitize_extension(".FLAC"), "flac");
        assert_eq!(sanitize_extension("../../evil"), "evil");
        assert_eq!(sanitize_extension("..."), "m4a");
    }
}
