package com.kresmusic.player

import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

data class AndroidTrack(
    val id: String,
    val title: String,
    val artist: String,
    val album: String? = null,
    val artworkUrl: String? = null,
    val durationText: String? = null
)

data class AndroidPlaylistCard(
    val browseId: String,
    val title: String,
    val subtitle: String,
    val artworkUrl: String?,
    val watchVideoId: String? = null
)

data class AndroidHomeSection(
    val title: String,
    val tracks: List<AndroidTrack>,
    val cards: List<AndroidPlaylistCard>
)

data class ResolvedStream(
    val url: String,
    val clientName: String,
    val isHls: Boolean,
    val bitrateKbps: Int
)

/**
 * Full YouTube Music InnerTube API client mirroring macOS `InnerTubeClient.swift` + `StreamResolver.swift`.
 */
class InnerTubeApi(private val authStore: YouTubeAuthStore) {

    fun fetchHome(): List<AndroidHomeSection> = fetchBrowseSections("FEmusic_home")

    fun fetchExplore(): List<AndroidHomeSection> = fetchBrowseSections("FEmusic_explore")

    fun fetchLibraryPlaylists(): List<AndroidPlaylistCard> {
        val json = postBrowse("FEmusic_liked_playlists") ?: return emptyList()
        val cards = mutableListOf<AndroidPlaylistCard>()
        collectTwoRowCards(json, cards)
        return cards.distinctBy { it.browseId }.take(40)
    }

    fun fetchLikedTracks(): List<AndroidTrack> = fetchPlaylistTracks("VLLM")

    fun fetchPlaylistTracks(browseId: String): List<AndroidTrack> {
        val normalized = if (browseId.startsWith("VL") || browseId.startsWith("MPRE") || browseId.startsWith("FE")) {
            browseId
        } else {
            "VL$browseId"
        }
        val json = postBrowse(normalized) ?: return emptyList()
        val tracks = mutableListOf<AndroidTrack>()
        collectResponsiveTracks(json, tracks)
        return tracks.distinctBy { it.id }.take(100)
    }

    fun searchSongs(query: String): List<AndroidTrack> {
        val body = webRemixContext().apply {
            put("query", query)
            put("params", "EgWKAQIIAWoKEAMQBBAJEAoQBQ%3D%3D")
        }
        val json = postMusicApi("search", body) ?: return emptyList()
        val tracks = mutableListOf<AndroidTrack>()
        collectResponsiveTracks(json, tracks)
        return tracks.distinctBy { it.id }.take(30)
    }

    fun fetchNextQueue(videoId: String): List<AndroidTrack> {
        val body = webRemixContext().apply {
            put("videoId", videoId)
            put("isAudioOnly", true)
        }
        val json = postMusicApi("next", body) ?: return emptyList()
        val tracks = mutableListOf<AndroidTrack>()
        collectPlaylistPanelTracks(json, tracks)
        return tracks.distinctBy { it.id }.filter { it.id != videoId }.take(25)
    }

    fun setLikeStatus(videoId: String, liked: Boolean): Boolean {
        if (!authStore.isSignedIn()) return false
        val endpoint = if (liked) "like/like" else "like/removelike"
        val body = webRemixContext().apply {
            put("target", JSONObject().apply { put("videoId", videoId) })
        }
        return postMusicApi(endpoint, body) != null
    }

    fun resolveStream(videoId: String): ResolvedStream? {
        // 1. IOS HLS (fast, native Media3 HLS support)
        fetchPlayerStream(
            videoId = videoId,
            clientName = "IOS",
            clientId = "5",
            clientVersion = "21.26.4",
            userAgent = "com.google.ios.youtube/21.26.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)",
            extra = mapOf(
                "osName" to "iPhone",
                "osVersion" to "18.3.2.22D82",
                "deviceMake" to "Apple",
                "deviceModel" to "iPhone16,2"
            ),
            preferHls = true
        )?.let { return it }

        // 2. ANDROID_VR progressive audio/mp4 fallback
        return fetchPlayerStream(
            videoId = videoId,
            clientName = "ANDROID_VR",
            clientId = "28",
            clientVersion = "1.65.10",
            userAgent = "com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip",
            extra = mapOf(
                "osName" to "Android",
                "osVersion" to "12L",
                "deviceMake" to "Oculus",
                "deviceModel" to "Quest 3",
                "androidSdkVersion" to 32
            ),
            preferHls = false
        )
    }

    // MARK: - Private InnerTube helpers

    private fun fetchBrowseSections(browseId: String): List<AndroidHomeSection> {
        val json = postBrowse(browseId) ?: return emptyList()
        val sections = mutableListOf<AndroidHomeSection>()
        collectCarouselSections(json, sections)
        return sections.filter { it.tracks.isNotEmpty() || it.cards.isNotEmpty() }.take(12)
    }

    private fun postBrowse(browseId: String): JSONObject? {
        val body = webRemixContext().apply {
            put("browseId", browseId)
        }
        return postMusicApi("browse", body)
    }

    private fun webRemixContext(): JSONObject = JSONObject().apply {
        put("context", JSONObject().apply {
            put("client", JSONObject().apply {
                put("clientName", "WEB_REMIX")
                put("clientVersion", "1.20260707.12.00")
                put("hl", "en")
                put("gl", "US")
            })
        })
    }

    private fun postMusicApi(endpoint: String, body: JSONObject): JSONObject? {
        return runCatching {
            val conn = URL("https://music.youtube.com/youtubei/v1/$endpoint?prettyPrint=false")
                .openConnection() as HttpURLConnection
            conn.requestMethod = "POST"
            conn.connectTimeout = 9000
            conn.readTimeout = 9000
            conn.doOutput = true
            conn.setRequestProperty("Content-Type", "application/json")
            conn.setRequestProperty("Origin", "https://music.youtube.com")
            conn.setRequestProperty("Referer", "https://music.youtube.com/")
            conn.setRequestProperty("X-YouTube-Client-Name", "67")
            conn.setRequestProperty("X-YouTube-Client-Version", "1.20260707.12.00")
            authStore.authHeaders().forEach { (k, v) -> conn.setRequestProperty(k, v) }
            conn.outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }

            if (conn.responseCode !in 200..299) return null
            val raw = conn.inputStream.bufferedReader().use { it.readText() }
            JSONObject(raw)
        }.getOrNull()
    }

    private fun fetchPlayerStream(
        videoId: String,
        clientName: String,
        clientId: String,
        clientVersion: String,
        userAgent: String,
        extra: Map<String, Any>,
        preferHls: Boolean
    ): ResolvedStream? {
        return runCatching {
            val clientObj = JSONObject().apply {
                put("clientName", clientName)
                put("clientVersion", clientVersion)
                put("hl", "en")
                put("gl", "US")
                extra.forEach { (k, v) -> put(k, v) }
            }
            val body = JSONObject().apply {
                put("context", JSONObject().apply {
                    put("client", clientObj)
                    put("user", JSONObject().apply { put("lockedSafetyMode", false) })
                })
                put("videoId", videoId)
                put("contentCheckOk", true)
                put("racyCheckOk", true)
            }.toString()

            val conn = URL("https://www.youtube.com/youtubei/v1/player?prettyPrint=false")
                .openConnection() as HttpURLConnection
            conn.requestMethod = "POST"
            conn.connectTimeout = 8000
            conn.readTimeout = 8000
            conn.doOutput = true
            conn.setRequestProperty("Content-Type", "application/json")
            conn.setRequestProperty("User-Agent", userAgent)
            conn.setRequestProperty("X-YouTube-Client-Name", clientId)
            conn.setRequestProperty("X-YouTube-Client-Version", clientVersion)
            conn.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }

            if (conn.responseCode !in 200..299) return null
            val json = JSONObject(conn.inputStream.bufferedReader().use { it.readText() })
            val streamingData = json.optJSONObject("streamingData") ?: return null

            if (preferHls) {
                streamingData.optString("hlsManifestUrl").takeIf { it.isNotBlank() }?.let {
                    return ResolvedStream(url = it, clientName = clientName, isHls = true, bitrateKbps = 128)
                }
            }

            val adaptive = streamingData.optJSONArray("adaptiveFormats") ?: return null
            var bestUrl: String? = null
            var bestBitrate = -1
            for (i in 0 until adaptive.length()) {
                val fmt = adaptive.optJSONObject(i) ?: continue
                val mime = fmt.optString("mimeType").lowercase()
                if (!mime.contains("audio/mp4") && !mime.contains("audio/m4a")) continue
                val url = fmt.optString("url").takeIf { it.isNotBlank() } ?: continue
                val br = fmt.optInt("bitrate", 0)
                if (br > bestBitrate) {
                    bestBitrate = br
                    bestUrl = url
                }
            }
            if (bestUrl != null) {
                ResolvedStream(
                    url = bestUrl,
                    clientName = clientName,
                    isHls = false,
                    bitrateKbps = (bestBitrate / 1000).coerceAtLeast(64)
                )
            } else {
                streamingData.optString("hlsManifestUrl").takeIf { it.isNotBlank() }?.let {
                    ResolvedStream(url = it, clientName = clientName, isHls = true, bitrateKbps = 128)
                }
            }
        }.getOrNull()
    }

    private fun collectCarouselSections(node: Any?, out: MutableList<AndroidHomeSection>) {
        when (node) {
            is JSONObject -> {
                val carousel = node.optJSONObject("musicCarouselShelfRenderer")
                if (carousel != null) {
                    val headerTitle = carousel.optJSONObject("header")
                        ?.optJSONObject("musicCarouselShelfBasicHeaderRenderer")
                        ?.optJSONObject("title")
                        ?.optJSONArray("runs")
                        ?.optJSONObject(0)
                        ?.optString("text")
                        ?.takeIf { it.isNotBlank() } ?: "Discover"
                    val contents = carousel.optJSONArray("contents")
                    val tracks = mutableListOf<AndroidTrack>()
                    val cards = mutableListOf<AndroidPlaylistCard>()
                    if (contents != null) {
                        for (i in 0 until contents.length()) {
                            val item = contents.optJSONObject(i) ?: continue
                            item.optJSONObject("musicResponsiveListItemRenderer")?.let { r ->
                                parseResponsiveTrack(r)?.let(tracks::add)
                            }
                            item.optJSONObject("musicTwoRowItemRenderer")?.let { r ->
                                parseTwoRowCard(r)?.let(cards::add)
                            }
                        }
                    }
                    if (tracks.isNotEmpty() || cards.isNotEmpty()) {
                        out.add(AndroidHomeSection(headerTitle, tracks.distinctBy { it.id }, cards.distinctBy { it.browseId + it.watchVideoId }))
                    }
                    return
                }
                val keys = node.keys()
                while (keys.hasNext()) {
                    collectCarouselSections(node.opt(keys.next()), out)
                }
            }
            is JSONArray -> {
                for (i in 0 until node.length()) {
                    collectCarouselSections(node.opt(i), out)
                }
            }
        }
    }

    private fun collectTwoRowCards(node: Any?, out: MutableList<AndroidPlaylistCard>) {
        when (node) {
            is JSONObject -> {
                node.optJSONObject("musicTwoRowItemRenderer")?.let { r ->
                    parseTwoRowCard(r)?.let(out::add)
                    return
                }
                val keys = node.keys()
                while (keys.hasNext()) collectTwoRowCards(node.opt(keys.next()), out)
            }
            is JSONArray -> {
                for (i in 0 until node.length()) collectTwoRowCards(node.opt(i), out)
            }
        }
    }

    private fun parseTwoRowCard(r: JSONObject): AndroidPlaylistCard? {
        val title = joinRuns(r.optJSONObject("title")) ?: return null
        val subtitle = joinRuns(r.optJSONObject("subtitle")) ?: ""
        val nav = r.optJSONObject("navigationEndpoint")
        val browseId = nav?.optJSONObject("browseEndpoint")?.optString("browseId")?.takeIf { it.isNotBlank() }
        val watchId = nav?.optJSONObject("watchEndpoint")?.optString("videoId")?.takeIf { it.isNotBlank() }
        if (browseId == null && watchId == null) return null
        val art = extractBestThumbnail(r.optJSONObject("thumbnailRenderer"))
        return AndroidPlaylistCard(
            browseId = browseId ?: "",
            title = title,
            subtitle = subtitle,
            artworkUrl = art,
            watchVideoId = watchId
        )
    }

    private fun collectResponsiveTracks(node: Any?, out: MutableList<AndroidTrack>) {
        when (node) {
            is JSONObject -> {
                node.optJSONObject("musicResponsiveListItemRenderer")?.let { r ->
                    parseResponsiveTrack(r)?.let(out::add)
                    return
                }
                val keys = node.keys()
                while (keys.hasNext()) collectResponsiveTracks(node.opt(keys.next()), out)
            }
            is JSONArray -> {
                for (i in 0 until node.length()) collectResponsiveTracks(node.opt(i), out)
            }
        }
    }

    private fun parseResponsiveTrack(renderer: JSONObject): AndroidTrack? {
        val videoId = renderer.optJSONObject("playlistItemData")?.optString("videoId")?.takeIf { it.isNotBlank() }
            ?: renderer.optJSONObject("overlay")
                ?.optJSONObject("musicItemThumbnailOverlayRenderer")
                ?.optJSONObject("content")
                ?.optJSONObject("musicPlayButtonRenderer")
                ?.optJSONObject("playNavigationEndpoint")
                ?.optJSONObject("watchEndpoint")
                ?.optString("videoId")
                ?.takeIf { it.isNotBlank() }
            ?: return null

        val flex = renderer.optJSONArray("flexColumns") ?: return null
        val title = flex.optJSONObject(0)
            ?.optJSONObject("musicResponsiveListItemFlexColumnRenderer")
            ?.optJSONObject("text")
            ?.let(::joinRuns)
            ?.takeIf { it.isNotBlank() } ?: return null

        val artist = flex.optJSONObject(1)
            ?.optJSONObject("musicResponsiveListItemFlexColumnRenderer")
            ?.optJSONObject("text")
            ?.optJSONArray("runs")
            ?.optJSONObject(0)
            ?.optString("text")
            ?.takeIf { it.isNotBlank() } ?: "Unknown Artist"

        val art = extractBestThumbnail(renderer.optJSONObject("thumbnail"))
        return AndroidTrack(id = videoId, title = title, artist = artist, artworkUrl = art)
    }

    private fun collectPlaylistPanelTracks(node: Any?, out: MutableList<AndroidTrack>) {
        when (node) {
            is JSONObject -> {
                node.optJSONObject("playlistPanelVideoRenderer")?.let { r ->
                    val vid = r.optString("videoId").takeIf { it.isNotBlank() } ?: return
                    val title = joinRuns(r.optJSONObject("title")) ?: return
                    val artist = joinRuns(r.optJSONObject("shortBylineText")) ?: "Unknown Artist"
                    val art = extractBestThumbnail(r.optJSONObject("thumbnail"))
                    out.add(AndroidTrack(id = vid, title = title, artist = artist, artworkUrl = art))
                    return
                }
                val keys = node.keys()
                while (keys.hasNext()) collectPlaylistPanelTracks(node.opt(keys.next()), out)
            }
            is JSONArray -> {
                for (i in 0 until node.length()) collectPlaylistPanelTracks(node.opt(i), out)
            }
        }
    }

    private fun joinRuns(textObj: JSONObject?): String? {
        val runs = textObj?.optJSONArray("runs") ?: return null
        val sb = StringBuilder()
        for (i in 0 until runs.length()) {
            sb.append(runs.optJSONObject(i)?.optString("text").orEmpty())
        }
        return sb.toString().trim().takeIf { it.isNotEmpty() }
    }

    private fun extractBestThumbnail(container: JSONObject?): String? {
        val thumbs = container?.optJSONObject("musicThumbnailRenderer")
            ?.optJSONObject("thumbnail")
            ?.optJSONArray("thumbnails")
            ?: container?.optJSONArray("thumbnails")
            ?: return null
        if (thumbs.length() == 0) return null
        val raw = thumbs.optJSONObject(thumbs.length() - 1)?.optString("url")?.takeIf { it.isNotBlank() } ?: return null
        // Upgrade Google lh3 thumbnails to crisp 600px square just like macOS highResArtworkURL.
        return raw.replace(Regex("=w\\d+-h\\d+[^&\\s]*"), "=w600-h600-l90-rj")
    }
}
