package com.kresmusic.player

import android.content.Context
import uniffi.kres_ffi.FfiLyricsDocument
import uniffi.kres_ffi.FfiReplaySummary
import uniffi.kres_ffi.FfiSecretStore
import uniffi.kres_ffi.KresCoreHandle
import java.io.File

private class AndroidSecretStore(context: Context) : FfiSecretStore {
    private val prefs = context.getSharedPreferences("kres_rust_secrets", Context.MODE_PRIVATE)

    override fun getSecret(key: String): String? = prefs.getString(key, null)

    override fun setSecret(key: String, value: String): Boolean {
        prefs.edit().putString(key, value).apply()
        return true
    }

    override fun deleteSecret(key: String): Boolean {
        prefs.edit().remove(key).apply()
        return true
    }
}

/**
 * Facade around the shared Rust `KresCoreHandle` (SQLite WAL, word-synced lyrics waterfall,
 * and Replay listening stats) via UniFFI Kotlin bindings.
 */
class RustCoreClient(context: Context) {
    private val handle: KresCoreHandle?
    val statusText: String

    init {
        val dbDir = File(context.filesDir, "kres").apply { mkdirs() }
        val dbPath = File(dbDir, "kres.db").absolutePath
        var opened: KresCoreHandle? = null
        var status = "Unavailable"
        runCatching {
            opened = KresCoreHandle.open(dbPath, AndroidSecretStore(context))
            status = opened?.ping() ?: "Connected"
        }.onFailure { err ->
            status = "Rust core init error: ${err.message ?: "unknown"}"
        }
        this.handle = opened
        this.statusText = status
    }

    fun fetchLyrics(
        trackId: String,
        title: String,
        artist: String,
        album: String? = null,
        durationSecs: Int? = null
    ): FfiLyricsDocument? {
        val h = handle ?: return null
        return runCatching {
            h.fetchLyrics(
                trackId = trackId,
                title = title,
                artist = artist,
                album = album,
                durationSecs = durationSecs?.takeIf { it > 0 }?.toUInt()
            )
        }.getOrNull()
    }

    fun recordPlay(
        trackId: String,
        title: String,
        artist: String?,
        album: String?,
        listenedMs: Long,
        completed: Boolean,
        privateSession: Boolean
    ) {
        val h = handle ?: return
        runCatching {
            h.recordPlay(
                trackId = trackId,
                source = "ytmusic",
                title = title,
                artist = artist,
                album = album,
                listenedMs = listenedMs.coerceAtLeast(0L).toULong(),
                completed = completed,
                privateSession = privateSession
            )
        }
    }

    fun computeReplay(days: Int = 30, limit: Int = 20): FfiReplaySummary? {
        val h = handle ?: return null
        return runCatching {
            h.computeReplay(days.toUInt(), limit.toUInt())
        }.getOrNull()
    }
}
