package com.kresmusic.player

import android.content.ComponentName
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.GraphicEq
import androidx.compose.material.icons.rounded.MusicNote
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.SkipNext
import androidx.compose.material.icons.rounded.SkipPrevious
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.Player
import androidx.media3.session.MediaController
import androidx.media3.session.SessionToken
import com.google.common.util.concurrent.ListenableFuture
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

private val KresBgTop = Color(0xFF0B1020)
private val KresBgBottom = Color(0xFF141C33)
private val KresSurface = Color(0xFF1C2540)
private val KresAccent = Color(0xFF38BDF8)

private val KresDarkScheme = darkColorScheme(
    primary = KresAccent,
    onPrimary = Color(0xFF06101B),
    background = KresBgTop,
    onBackground = Color(0xFFF8FAFC),
    surface = KresSurface,
    onSurface = Color(0xFFF8FAFC),
    surfaceVariant = Color(0xFF24304F),
    onSurfaceVariant = Color(0xFF94A3B8)
)

data class AndroidTrack(
    val id: String,
    val title: String,
    val artist: String,
    val artworkUrl: String?
)

class MainActivity : ComponentActivity() {
    private var controllerFuture: ListenableFuture<MediaController>? = null
    private var controllerState = mutableStateOf<MediaController?>(null)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            MaterialTheme(colorScheme = KresDarkScheme) {
                Surface(modifier = Modifier.fillMaxSize(), color = KresBgTop) {
                    KresMusicApp(controller = controllerState.value)
                }
            }
        }
    }

    override fun onStart() {
        super.onStart()
        val sessionToken = SessionToken(this, ComponentName(this, PlaybackService::class.java))
        val future = MediaController.Builder(this, sessionToken).buildAsync()
        controllerFuture = future
        future.addListener(
            { controllerState.value = runCatching { future.get() }.getOrNull() },
            ContextCompat.getMainExecutor(this)
        )
    }

    override fun onStop() {
        controllerFuture?.let { MediaController.releaseFuture(it) }
        controllerFuture = null
        controllerState.value = null
        super.onStop()
    }
}

@Composable
private fun KresMusicApp(controller: MediaController?) {
    val scope = rememberCoroutineScope()
    var selectedTab by remember { mutableIntStateOf(0) }
    var searchQuery by remember { mutableStateOf("") }
    var results by remember { mutableStateOf<List<AndroidTrack>>(emptyList()) }
    var isSearching by remember { mutableStateOf(false) }
    var isLoadingTrack by remember { mutableStateOf(false) }
    var errorMessage by remember { mutableStateOf<String?>(null) }

    var queue by remember { mutableStateOf<List<AndroidTrack>>(emptyList()) }
    var currentIndex by remember { mutableIntStateOf(-1) }
    val currentTrack = queue.getOrNull(currentIndex)

    var isPlaying by remember { mutableStateOf(false) }
    var positionMs by remember { mutableLongStateOf(0L) }
    var durationMs by remember { mutableLongStateOf(0L) }

    fun playAt(index: Int, sourceQueue: List<AndroidTrack> = queue) {
        val track = sourceQueue.getOrNull(index) ?: return
        queue = sourceQueue
        currentIndex = index
        errorMessage = null
        isLoadingTrack = true
        selectedTab = 1

        scope.launch {
            val streamUrl = withContext(Dispatchers.IO) { resolveStreamUrl(track.id) }
            isLoadingTrack = false
            if (streamUrl == null) {
                errorMessage = "Could not load stream for \"${track.title}\". Try another track."
                return@launch
            }
            val player = controller
            if (player == null) {
                errorMessage = "Playback service is starting. Tap Play again in a moment."
                return@launch
            }
            val metadata = MediaMetadata.Builder()
                .setTitle(track.title)
                .setArtist(track.artist)
                .build()
            val item = MediaItem.Builder()
                .setMediaId(track.id)
                .setUri(streamUrl)
                .setMediaMetadata(metadata)
                .build()
            player.setMediaItem(item)
            player.prepare()
            player.play()
        }
    }

    LaunchedEffect(controller) {
        val player = controller ?: return@LaunchedEffect
        val listener = object : Player.Listener {
            override fun onIsPlayingChanged(playing: Boolean) {
                isPlaying = playing
            }

            override fun onPlaybackStateChanged(playbackState: Int) {
                if (playbackState == Player.STATE_ENDED && currentIndex + 1 < queue.size) {
                    playAt(currentIndex + 1)
                }
            }
        }
        player.addListener(listener)
        while (true) {
            isPlaying = player.isPlaying
            positionMs = player.currentPosition.coerceAtLeast(0L)
            durationMs = player.duration.takeIf { it > 0 } ?: 0L
            delay(500L)
        }
    }

    fun performSearch() {
        val trimmed = searchQuery.trim()
        if (trimmed.isEmpty()) return
        isSearching = true
        errorMessage = null
        scope.launch {
            val found = withContext(Dispatchers.IO) { searchYouTubeMusic(trimmed) }
            isSearching = false
            results = found
            if (found.isEmpty()) {
                errorMessage = "No songs found for \"$trimmed\"."
            }
        }
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Brush.verticalGradient(listOf(KresBgTop, KresBgBottom)))
    ) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
        ) {
            Box(modifier = Modifier.weight(1f).fillMaxWidth()) {
                if (selectedTab == 0) {
                    SearchScreen(
                        query = searchQuery,
                        onQueryChange = { searchQuery = it },
                        onSearch = ::performSearch,
                        isSearching = isSearching,
                        results = results,
                        currentTrackId = currentTrack?.id,
                        errorMessage = errorMessage,
                        onTrackClick = { idx -> playAt(idx, results) }
                    )
                } else {
                    NowPlayingScreen(
                        track = currentTrack,
                        isPlaying = isPlaying,
                        isLoading = isLoadingTrack,
                        positionMs = positionMs,
                        durationMs = durationMs,
                        errorMessage = errorMessage,
                        onTogglePlayPause = {
                            val player = controller ?: return@NowPlayingScreen
                            if (player.isPlaying) player.pause() else player.play()
                        },
                        onPrevious = {
                            if (currentIndex > 0) playAt(currentIndex - 1)
                        },
                        onNext = {
                            if (currentIndex + 1 < queue.size) playAt(currentIndex + 1)
                        },
                        onSeek = { targetMs ->
                            controller?.seekTo(targetMs)
                            positionMs = targetMs
                        }
                    )
                }
            }

            NavigationBar(
                containerColor = Color(0xCC0E1528),
                modifier = Modifier.navigationBarsPadding()
            ) {
                NavigationBarItem(
                    selected = selectedTab == 0,
                    onClick = { selectedTab = 0 },
                    icon = { Icon(Icons.Rounded.Search, contentDescription = "Search") },
                    label = { Text("Search") },
                    colors = NavigationBarItemDefaults.colors(
                        selectedIconColor = KresAccent,
                        selectedTextColor = KresAccent,
                        indicatorColor = KresAccent.copy(alpha = 0.16f)
                    )
                )
                NavigationBarItem(
                    selected = selectedTab == 1,
                    onClick = { selectedTab = 1 },
                    icon = { Icon(Icons.Rounded.GraphicEq, contentDescription = "Now Playing") },
                    label = { Text("Playing") },
                    colors = NavigationBarItemDefaults.colors(
                        selectedIconColor = KresAccent,
                        selectedTextColor = KresAccent,
                        indicatorColor = KresAccent.copy(alpha = 0.16f)
                    )
                )
            }
        }
    }
}

@Composable
private fun SearchScreen(
    query: String,
    onQueryChange: (String) -> Unit,
    onSearch: () -> Unit,
    isSearching: Boolean,
    results: List<AndroidTrack>,
    currentTrackId: String?,
    errorMessage: String?,
    onTrackClick: (Int) -> Unit
) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 16.dp, vertical = 12.dp)
    ) {
        Text(
            text = "KresMusic",
            style = MaterialTheme.typography.headlineMedium,
            fontWeight = FontWeight.Bold,
            color = Color.White,
            modifier = Modifier.padding(bottom = 12.dp)
        )

        OutlinedTextField(
            value = query,
            onValueChange = onQueryChange,
            placeholder = { Text("Search songs, artists, albums") },
            singleLine = true,
            leadingIcon = { Icon(Icons.Rounded.Search, contentDescription = null) },
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
            keyboardActions = KeyboardActions(onSearch = { onSearch() }),
            shape = RoundedCornerShape(16.dp),
            colors = OutlinedTextFieldDefaults.colors(
                focusedContainerColor = KresSurface,
                unfocusedContainerColor = KresSurface.copy(alpha = 0.78f),
                focusedBorderColor = KresAccent,
                unfocusedBorderColor = Color.White.copy(alpha = 0.12f)
            ),
            modifier = Modifier.fillMaxWidth()
        )

        Spacer(modifier = Modifier.height(12.dp))

        if (isSearching) {
            Box(modifier = Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = KresAccent)
            }
        } else if (errorMessage != null && results.isEmpty()) {
            Text(
                text = errorMessage,
                color = Color(0xFFFCA5A5),
                style = MaterialTheme.typography.bodyMedium,
                modifier = Modifier.padding(top = 8.dp)
            )
        } else if (results.isEmpty()) {
            Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Icon(
                        imageVector = Icons.Rounded.MusicNote,
                        contentDescription = null,
                        tint = Color.White.copy(alpha = 0.4f),
                        modifier = Modifier.size(48.dp)
                    )
                    Spacer(modifier = Modifier.height(8.dp))
                    Text(
                        text = "Search YouTube Music to start listening",
                        color = Color.White.copy(alpha = 0.65f),
                        style = MaterialTheme.typography.bodyMedium
                    )
                }
            }
        } else {
            LazyColumn(
                contentPadding = PaddingValues(bottom = 16.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                itemsIndexed(results, key = { idx, item -> "${item.id}_$idx" }) { idx, track ->
                    val isCurrent = track.id == currentTrackId
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(14.dp))
                            .background(if (isCurrent) KresAccent.copy(alpha = 0.18f) else KresSurface.copy(alpha = 0.55f))
                            .clickable { onTrackClick(idx) }
                            .padding(10.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        NetworkArtwork(
                            url = track.artworkUrl,
                            modifier = Modifier
                                .size(50.dp)
                                .clip(RoundedCornerShape(10.dp))
                        )
                        Spacer(modifier = Modifier.width(12.dp))
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = track.title,
                                color = if (isCurrent) KresAccent else Color.White,
                                fontWeight = FontWeight.SemiBold,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                            Text(
                                text = track.artist,
                                color = Color.White.copy(alpha = 0.68f),
                                style = MaterialTheme.typography.bodySmall,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun NowPlayingScreen(
    track: AndroidTrack?,
    isPlaying: Boolean,
    isLoading: Boolean,
    positionMs: Long,
    durationMs: Long,
    errorMessage: String?,
    onTogglePlayPause: () -> Unit,
    onPrevious: () -> Unit,
    onNext: () -> Unit,
    onSeek: (Long) -> Unit
) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 28.dp, vertical = 20.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center
    ) {
        if (track == null) {
            Icon(
                imageVector = Icons.Rounded.MusicNote,
                contentDescription = null,
                tint = Color.White.copy(alpha = 0.35f),
                modifier = Modifier.size(72.dp)
            )
            Spacer(modifier = Modifier.height(12.dp))
            Text("Nothing Playing", style = MaterialTheme.typography.titleLarge, color = Color.White)
            Spacer(modifier = Modifier.height(4.dp))
            Text(
                "Pick a song in Search to start playing",
                style = MaterialTheme.typography.bodyMedium,
                color = Color.White.copy(alpha = 0.65f)
            )
            return@Column
        }

        NetworkArtwork(
            url = track.artworkUrl,
            modifier = Modifier
                .fillMaxWidth(0.84f)
                .aspectRatio(1f)
                .clip(RoundedCornerShape(24.dp))
        )

        Spacer(modifier = Modifier.height(24.dp))

        Text(
            text = track.title,
            style = MaterialTheme.typography.headlineSmall,
            fontWeight = FontWeight.Bold,
            color = Color.White,
            textAlign = TextAlign.Center,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis
        )
        Spacer(modifier = Modifier.height(4.dp))
        Text(
            text = track.artist,
            style = MaterialTheme.typography.bodyLarge,
            color = Color.White.copy(alpha = 0.72f),
            textAlign = TextAlign.Center,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )

        if (errorMessage != null) {
            Spacer(modifier = Modifier.height(8.dp))
            Text(
                text = errorMessage,
                color = Color(0xFFFCA5A5),
                style = MaterialTheme.typography.bodySmall,
                textAlign = TextAlign.Center
            )
        }

        Spacer(modifier = Modifier.height(20.dp))

        val sliderMax = durationMs.coerceAtLeast(1L).toFloat()
        Slider(
            value = positionMs.coerceIn(0L, durationMs.coerceAtLeast(1L)).toFloat(),
            onValueChange = { onSeek(it.toLong()) },
            valueRange = 0f..sliderMax,
            colors = SliderDefaults.colors(
                thumbColor = KresAccent,
                activeTrackColor = KresAccent,
                inactiveTrackColor = Color.White.copy(alpha = 0.2f)
            ),
            modifier = Modifier.fillMaxWidth()
        )
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text(formatTime(positionMs), color = Color.White.copy(alpha = 0.65f), style = MaterialTheme.typography.labelSmall)
            Text(formatTime(durationMs), color = Color.White.copy(alpha = 0.65f), style = MaterialTheme.typography.labelSmall)
        }

        Spacer(modifier = Modifier.height(16.dp))

        Row(
            horizontalArrangement = Arrangement.spacedBy(24.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            IconButton(onClick = onPrevious, modifier = Modifier.size(52.dp)) {
                Icon(Icons.Rounded.SkipPrevious, contentDescription = "Previous", tint = Color.White, modifier = Modifier.size(34.dp))
            }

            Box(
                modifier = Modifier
                    .size(72.dp)
                    .clip(CircleShape)
                    .background(KresAccent)
                    .clickable(enabled = !isLoading, onClick = onTogglePlayPause),
                contentAlignment = Alignment.Center
            ) {
                if (isLoading) {
                    CircularProgressIndicator(color = Color(0xFF06101B), modifier = Modifier.size(28.dp), strokeWidth = 3.dp)
                } else {
                    Icon(
                        imageVector = if (isPlaying) Icons.Rounded.Pause else Icons.Rounded.PlayArrow,
                        contentDescription = if (isPlaying) "Pause" else "Play",
                        tint = Color(0xFF06101B),
                        modifier = Modifier.size(40.dp)
                    )
                }
            }

            IconButton(onClick = onNext, modifier = Modifier.size(52.dp)) {
                Icon(Icons.Rounded.SkipNext, contentDescription = "Next", tint = Color.White, modifier = Modifier.size(34.dp))
            }
        }
    }
}

@Composable
private fun NetworkArtwork(url: String?, modifier: Modifier = Modifier) {
    var bitmap by remember(url) { mutableStateOf<Bitmap?>(null) }

    LaunchedEffect(url) {
        bitmap = if (url.isNullOrBlank()) null else withContext(Dispatchers.IO) {
            runCatching {
                val conn = URL(url).openConnection() as HttpURLConnection
                conn.connectTimeout = 5000
                conn.readTimeout = 5000
                conn.inputStream.use { BitmapFactory.decodeStream(it) }
            }.getOrNull()
        }
    }

    Box(
        modifier = modifier.background(KresSurface),
        contentAlignment = Alignment.Center
    ) {
        val loaded = bitmap
        if (loaded != null) {
            Image(
                bitmap = loaded.asImageBitmap(),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize()
            )
        } else {
            Icon(
                imageVector = Icons.Rounded.MusicNote,
                contentDescription = null,
                tint = Color.White.copy(alpha = 0.45f),
                modifier = Modifier.size(24.dp)
            )
        }
    }
}

private fun formatTime(ms: Long): String {
    val totalSec = (ms / 1000L).coerceAtLeast(0L)
    val min = totalSec / 60L
    val sec = totalSec % 60L
    return "%d:%02d".format(min, sec)
}

private fun searchYouTubeMusic(query: String): List<AndroidTrack> {
    return runCatching {
        val body = JSONObject().apply {
            put("context", JSONObject().apply {
                put("client", JSONObject().apply {
                    put("clientName", "WEB_REMIX")
                    put("clientVersion", "1.20260707.12.00")
                    put("hl", "en")
                    put("gl", "US")
                })
            })
            put("query", query)
            put("params", "EgWKAQIIAWoKEAMQBBAJEAoQBQ%3D%3D")
        }.toString()

        val conn = URL("https://music.youtube.com/youtubei/v1/search?prettyPrint=false").openConnection() as HttpURLConnection
        conn.requestMethod = "POST"
        conn.connectTimeout = 8000
        conn.readTimeout = 8000
        conn.doOutput = true
        conn.setRequestProperty("Content-Type", "application/json")
        conn.setRequestProperty("Origin", "https://music.youtube.com")
        conn.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }

        if (conn.responseCode !in 200..299) return emptyList()
        val raw = conn.inputStream.bufferedReader().use { it.readText() }
        val json = JSONObject(raw)
        val tracks = mutableListOf<AndroidTrack>()
        collectMusicItems(json, tracks)
        tracks.distinctBy { it.id }.take(25)
    }.getOrDefault(emptyList())
}

private fun collectMusicItems(node: Any?, out: MutableList<AndroidTrack>) {
    when (node) {
        is JSONObject -> {
            val renderer = node.optJSONObject("musicResponsiveListItemRenderer")
            if (renderer != null) {
                parseResponsiveTrack(renderer)?.let(out::add)
            }
            val keys = node.keys()
            while (keys.hasNext()) {
                collectMusicItems(node.opt(keys.next()), out)
            }
        }
        is JSONArray -> {
            for (i in 0 until node.length()) {
                collectMusicItems(node.opt(i), out)
            }
        }
    }
}

private fun parseResponsiveTrack(renderer: JSONObject): AndroidTrack? {
    val videoId = renderer.optJSONObject("playlistItemData")?.optString("videoId")
        ?.takeIf { it.isNotBlank() } ?: return null
    val flex = renderer.optJSONArray("flexColumns") ?: return null
    val title = flex.optJSONObject(0)
        ?.optJSONObject("musicResponsiveListItemFlexColumnRenderer")
        ?.optJSONObject("text")
        ?.optJSONArray("runs")
        ?.optJSONObject(0)
        ?.optString("text")
        ?.takeIf { it.isNotBlank() } ?: return null

    val artist = flex.optJSONObject(1)
        ?.optJSONObject("musicResponsiveListItemFlexColumnRenderer")
        ?.optJSONObject("text")
        ?.optJSONArray("runs")
        ?.optJSONObject(0)
        ?.optString("text")
        ?.takeIf { it.isNotBlank() } ?: "Unknown Artist"

    val thumbs = renderer.optJSONObject("thumbnail")
        ?.optJSONObject("musicThumbnailRenderer")
        ?.optJSONObject("thumbnail")
        ?.optJSONArray("thumbnails")
    val artUrl = if (thumbs != null && thumbs.length() > 0) {
        thumbs.optJSONObject(thumbs.length() - 1)?.optString("url")?.takeIf { it.isNotBlank() }
    } else {
        null
    }

    return AndroidTrack(id = videoId, title = title, artist = artist, artworkUrl = artUrl)
}

private fun resolveStreamUrl(videoId: String): String? {
    // 1. Try IOS HLS manifest (fast, native ExoPlayer HLS support)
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

    // 2. Fallback to ANDROID_VR direct audio/mp4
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

private fun fetchPlayerStream(
    videoId: String,
    clientName: String,
    clientId: String,
    clientVersion: String,
    userAgent: String,
    extra: Map<String, Any>,
    preferHls: Boolean
): String? {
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

        val conn = URL("https://www.youtube.com/youtubei/v1/player?prettyPrint=false").openConnection() as HttpURLConnection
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
            streamingData.optString("hlsManifestUrl").takeIf { it.isNotBlank() }?.let { return it }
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
        bestUrl ?: streamingData.optString("hlsManifestUrl").takeIf { it.isNotBlank() }
    }.getOrNull()
}
