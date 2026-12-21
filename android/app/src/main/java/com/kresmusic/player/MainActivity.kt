package com.kresmusic.player

import android.content.ComponentName
import android.graphics.Color as AndroidColor
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Explore
import androidx.compose.material.icons.rounded.Home
import androidx.compose.material.icons.rounded.LibraryMusic
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.SkipNext
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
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
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import com.kyant.backdrop.backdrops.layerBackdrop
import com.kyant.backdrop.backdrops.rememberLayerBackdrop
import kotlin.math.roundToInt
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.session.MediaController
import androidx.media3.session.SessionToken
import com.google.common.util.concurrent.ListenableFuture
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import uniffi.kres_ffi.FfiLyricsDocument
import uniffi.kres_ffi.FfiReplaySummary

private val KresDarkScheme = darkColorScheme(
    primary = Color(0xFFFA2D48),
    background = KresColors.BaseBackground,
    surface = Color(0xFF14161E),
    onBackground = Color.White,
    onSurface = Color.White
)

class MainActivity : ComponentActivity() {
    private var controllerFuture: ListenableFuture<MediaController>? = null
    private val controllerState = mutableStateOf<MediaController?>(null)
    private lateinit var authStore: YouTubeAuthStore
    private lateinit var innerTube: InnerTubeApi
    private lateinit var rustCore: RustCoreClient

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.dark(AndroidColor.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.dark(AndroidColor.TRANSPARENT)
        )
        authStore = YouTubeAuthStore(applicationContext)
        innerTube = InnerTubeApi(authStore)
        rustCore = RustCoreClient(applicationContext)

        setContent {
            MaterialTheme(colorScheme = KresDarkScheme) {
                Surface(modifier = Modifier.fillMaxSize(), color = KresColors.BaseBackground) {
                    KresMusicRoot(
                        controller = controllerState.value,
                        authStore = authStore,
                        innerTube = innerTube,
                        rustCore = rustCore
                    )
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
private fun KresMusicRoot(
    controller: MediaController?,
    authStore: YouTubeAuthStore,
    innerTube: InnerTubeApi,
    rustCore: RustCoreClient
) {
    val scope = rememberCoroutineScope()

    // Navigation: 0=Home, 1=Explore, 2=Search, 3=Library, 4=Replay & Settings
    var selectedTab by remember { mutableIntStateOf(0) }
    var isNowPlayingExpanded by remember { mutableStateOf(false) }
    var showLoginDialog by remember { mutableStateOf(false) }
    var showAudioLabsDialog by remember { mutableStateOf(false) }

    // Auth & Preferences
    var isSignedIn by remember { mutableStateOf(authStore.isSignedIn()) }
    var songReactiveBackdrop by remember { mutableStateOf(true) }
    var isPrivateSession by remember { mutableStateOf(false) }

    // Content state
    var homeSections by remember { mutableStateOf<List<AndroidHomeSection>>(emptyList()) }
    var isLoadingHome by remember { mutableStateOf(false) }
    var exploreSections by remember { mutableStateOf<List<AndroidHomeSection>>(emptyList()) }
    var isLoadingExplore by remember { mutableStateOf(false) }

    var searchQuery by remember { mutableStateOf("") }
    var searchResults by remember { mutableStateOf<List<AndroidTrack>>(emptyList()) }
    var isSearching by remember { mutableStateOf(false) }

    var libraryPlaylists by remember { mutableStateOf<List<AndroidPlaylistCard>>(emptyList()) }
    var likedTracks by remember { mutableStateOf<List<AndroidTrack>>(emptyList()) }
    var likedTrackIds by remember { mutableStateOf<Set<String>>(emptySet()) }
    var isLoadingLibrary by remember { mutableStateOf(false) }
    var openPlaylistTitle by remember { mutableStateOf<String?>(null) }
    var openPlaylistTracks by remember { mutableStateOf<List<AndroidTrack>>(emptyList()) }
    var isLoadingPlaylist by remember { mutableStateOf(false) }

    var replaySummary by remember { mutableStateOf<FfiReplaySummary?>(null) }

    // Playback state
    var queue by remember { mutableStateOf<List<AndroidTrack>>(emptyList()) }
    var currentIndex by remember { mutableIntStateOf(-1) }
    val currentTrack = queue.getOrNull(currentIndex)
    var currentStream by remember { mutableStateOf<ResolvedStream?>(null) }
    var palette by remember { mutableStateOf(KresPalette.Default) }
    var isPlaying by remember { mutableStateOf(false) }
    var isLoadingTrack by remember { mutableStateOf(false) }
    var isShuffle by remember { mutableStateOf(false) }
    var repeatMode by remember { mutableIntStateOf(0) } // 0=off, 1=all, 2=one
    var positionMs by remember { mutableLongStateOf(0L) }
    var durationMs by remember { mutableLongStateOf(0L) }
    var errorMessage by remember { mutableStateOf<String?>(null) }

    // Lyrics state (powered by shared Rust kres-ffi!)
    var currentLyrics by remember { mutableStateOf<FfiLyricsDocument?>(null) }
    var isLoadingLyrics by remember { mutableStateOf(false) }

    fun loadHome() {
        isLoadingHome = true
        scope.launch {
            homeSections = withContext(Dispatchers.IO) { innerTube.fetchHome() }
            isLoadingHome = false
        }
    }

    fun loadExplore() {
        isLoadingExplore = true
        scope.launch {
            exploreSections = withContext(Dispatchers.IO) { innerTube.fetchExplore() }
            isLoadingExplore = false
        }
    }

    fun loadLibrary() {
        if (!isSignedIn) return
        isLoadingLibrary = true
        scope.launch {
            val (pls, liked) = withContext(Dispatchers.IO) {
                innerTube.fetchLibraryPlaylists() to innerTube.fetchLikedTracks()
            }
            libraryPlaylists = pls
            likedTracks = liked
            likedTrackIds = liked.map { it.id }.toSet()
            isLoadingLibrary = false
        }
    }

    fun loadReplay() {
        scope.launch {
            replaySummary = withContext(Dispatchers.IO) { rustCore.computeReplay(30, 15) }
        }
    }

    fun loadLyricsFor(track: AndroidTrack) {
        currentLyrics = null
        isLoadingLyrics = true
        scope.launch {
            val doc = withContext(Dispatchers.IO) {
                rustCore.fetchLyrics(track.id, track.title, track.artist, track.album, (durationMs / 1000L).toInt().takeIf { it > 0 })
            }
            if (queue.getOrNull(currentIndex)?.id == track.id) {
                currentLyrics = doc
                isLoadingLyrics = false
            }
        }
    }

    fun playTrack(track: AndroidTrack, sourceQueue: List<AndroidTrack>) {
        // Record previous track into Rust SQLite Replay stats if listened >= 30s
        val prev = currentTrack
        if (prev != null && positionMs >= 30_000L) {
            val prevPos = positionMs
            val prevCompleted = durationMs > 0 && prevPos >= (durationMs * 0.85).toLong()
            scope.launch(Dispatchers.IO) {
                rustCore.recordPlay(prev.id, prev.title, prev.artist, prev.album, prevPos, prevCompleted, isPrivateSession)
            }
        }

        val targetQueue = if (sourceQueue.isNotEmpty()) sourceQueue else listOf(track)
        val idx = targetQueue.indexOfFirst { it.id == track.id }.coerceAtLeast(0)
        queue = targetQueue
        currentIndex = idx
        errorMessage = null
        isLoadingTrack = true
        currentStream = null
        positionMs = 0L
        durationMs = 0L

        loadLyricsFor(track)

        // Extract song-reactive palette from album art
        scope.launch {
            val bmp = loadArtworkBitmap(track.artworkUrl)
            if (queue.getOrNull(currentIndex)?.id == track.id) {
                palette = KresPalette.extract(bmp)
            }
        }

        // Resolve stream & play via Media3 PlaybackService
        scope.launch {
            val resolved = withContext(Dispatchers.IO) { innerTube.resolveStream(track.id) }
            isLoadingTrack = false
            if (resolved == null) {
                errorMessage = "Could not load stream for \"${track.title}\"."
                return@launch
            }
            currentStream = resolved
            val player = controller
            if (player == null) {
                errorMessage = "Playback service starting — tap Play again."
                return@launch
            }
            val metadata = MediaMetadata.Builder()
                .setTitle(track.title)
                .setArtist(track.artist)
                .build()
            val item = MediaItem.Builder()
                .setMediaId(track.id)
                .setUri(resolved.url)
                .setMediaMetadata(metadata)
                .build()
            player.setMediaItem(item)
            player.playbackParameters = PlaybackParameters(AudioLabsController.playbackSpeed)
            player.prepare()
            player.play()

            // AutoPlay radio if queue only has 1 item
            if (queue.size <= 1) {
                val radio = withContext(Dispatchers.IO) { innerTube.fetchNextQueue(track.id) }
                if (radio.isNotEmpty() && queue.getOrNull(currentIndex)?.id == track.id && queue.size <= 1) {
                    queue = queue + radio
                }
            }
        }
    }

    fun playNext() {
        if (queue.isEmpty()) return
        if (repeatMode == 2) {
            controller?.seekTo(0L)
            controller?.play()
            return
        }
        val nextIdx = when {
            isShuffle && queue.size > 1 -> queue.indices.filter { it != currentIndex }.random()
            currentIndex + 1 < queue.size -> currentIndex + 1
            repeatMode == 1 -> 0
            else -> return
        }
        playTrack(queue[nextIdx], queue)
    }

    fun playPrevious() {
        if (positionMs > 3000L) {
            controller?.seekTo(0L)
            return
        }
        if (currentIndex > 0) {
            playTrack(queue[currentIndex - 1], queue)
        } else if (repeatMode == 1 && queue.isNotEmpty()) {
            playTrack(queue.last(), queue)
        }
    }

    LaunchedEffect(Unit) {
        loadHome()
        loadLibrary()
        loadReplay()
    }

    LaunchedEffect(selectedTab) {
        if (selectedTab == 1 && exploreSections.isEmpty()) loadExplore()
        if (selectedTab == 3 && isSignedIn && libraryPlaylists.isEmpty()) loadLibrary()
        if (selectedTab == 4) loadReplay()
    }

    LaunchedEffect(controller) {
        val player = controller ?: return@LaunchedEffect
        val listener = object : Player.Listener {
            override fun onIsPlayingChanged(playing: Boolean) {
                isPlaying = playing
            }

            override fun onPlaybackStateChanged(playbackState: Int) {
                if (playbackState == Player.STATE_ENDED) {
                    playNext()
                }
            }
        }
        player.addListener(listener)
        while (true) {
            isPlaying = player.isPlaying
            positionMs = player.currentPosition.coerceAtLeast(0L)
            durationMs = player.duration.takeIf { it > 0 } ?: 0L
            delay(400L)
        }
    }

    val activeAccent by animateColorAsState(
        targetValue = if (currentTrack != null && songReactiveBackdrop) palette.accent else KresPalette.Default.accent,
        animationSpec = tween(700),
        label = "rootAccent"
    )
    val activeDeep by animateColorAsState(
        targetValue = if (currentTrack != null && songReactiveBackdrop) palette.deepTint else KresColors.BaseBackground,
        animationSpec = tween(800),
        label = "rootDeep"
    )
    val haptics = LocalHapticFeedback.current
    val mainBackdrop = rememberLayerBackdrop()

    // Android predictive/system back gesture hierarchy
    BackHandler(enabled = isNowPlayingExpanded || showAudioLabsDialog || showLoginDialog || openPlaylistTitle != null || selectedTab != 0) {
        when {
            showAudioLabsDialog -> showAudioLabsDialog = false
            showLoginDialog -> showLoginDialog = false
            isNowPlayingExpanded -> isNowPlayingExpanded = false
            openPlaylistTitle != null -> openPlaylistTitle = null
            selectedTab != 0 -> selectedTab = 0
        }
    }

    Box(modifier = Modifier.fillMaxSize()) {
        // Layer 1: Song-reactive backdrop + scrolling tab content captured into Kyant0 Liquid Glass Backdrop
        Box(
            modifier = Modifier
                .fillMaxSize()
                .layerBackdrop(mainBackdrop)
                .background(
                    Brush.verticalGradient(
                        colors = listOf(
                            activeAccent.copy(alpha = if (currentTrack != null && songReactiveBackdrop) 0.24f else 0.0f),
                            activeDeep,
                            KresColors.BaseBackground
                        )
                    )
                )
                .statusBarsPadding()
        ) {
            when (selectedTab) {
                0 -> HomeFeedScreen(
                    title = "Home",
                    sections = homeSections,
                    isLoading = isLoadingHome,
                    isSignedIn = isSignedIn,
                    currentTrackId = currentTrack?.id,
                    accent = activeAccent,
                    onRefresh = ::loadHome,
                    onSignInClick = { showLoginDialog = true },
                    onPlayTrack = ::playTrack,
                    onOpenCard = { card ->
                        if (card.watchVideoId != null) {
                            playTrack(
                                AndroidTrack(card.watchVideoId, card.title, card.subtitle, artworkUrl = card.artworkUrl),
                                emptyList()
                            )
                        } else if (card.browseId.isNotBlank()) {
                            selectedTab = 3
                            openPlaylistTitle = card.title
                            isLoadingPlaylist = true
                            scope.launch {
                                openPlaylistTracks = withContext(Dispatchers.IO) { innerTube.fetchPlaylistTracks(card.browseId) }
                                isLoadingPlaylist = false
                            }
                        }
                    }
                )

                1 -> HomeFeedScreen(
                    title = "Explore",
                    sections = exploreSections,
                    isLoading = isLoadingExplore,
                    isSignedIn = isSignedIn,
                    currentTrackId = currentTrack?.id,
                    accent = activeAccent,
                    onRefresh = ::loadExplore,
                    onSignInClick = { showLoginDialog = true },
                    onPlayTrack = ::playTrack,
                    onOpenCard = { card ->
                        if (card.watchVideoId != null) {
                            playTrack(
                                AndroidTrack(card.watchVideoId, card.title, card.subtitle, artworkUrl = card.artworkUrl),
                                emptyList()
                            )
                        } else if (card.browseId.isNotBlank()) {
                            selectedTab = 3
                            openPlaylistTitle = card.title
                            isLoadingPlaylist = true
                            scope.launch {
                                openPlaylistTracks = withContext(Dispatchers.IO) { innerTube.fetchPlaylistTracks(card.browseId) }
                                isLoadingPlaylist = false
                            }
                        }
                    }
                )

                2 -> SearchTabScreen(
                    query = searchQuery,
                    onQueryChange = { searchQuery = it },
                    onSearch = {
                        val q = searchQuery.trim()
                        if (q.isEmpty()) return@SearchTabScreen
                        isSearching = true
                        scope.launch {
                            searchResults = withContext(Dispatchers.IO) { innerTube.searchSongs(q) }
                            isSearching = false
                        }
                    },
                    isSearching = isSearching,
                    results = searchResults,
                    currentTrackId = currentTrack?.id,
                    accent = activeAccent,
                    onPlayTrack = ::playTrack
                )

                3 -> LibraryTabScreen(
                    isSignedIn = isSignedIn,
                    playlists = libraryPlaylists,
                    likedTracks = likedTracks,
                    selectedPlaylistTitle = openPlaylistTitle,
                    selectedPlaylistTracks = openPlaylistTracks,
                    isLoading = isLoadingLibrary || isLoadingPlaylist,
                    currentTrackId = currentTrack?.id,
                    accent = activeAccent,
                    onSignInClick = { showLoginDialog = true },
                    onOpenPlaylist = { browseId, title ->
                        openPlaylistTitle = title
                        isLoadingPlaylist = true
                        scope.launch {
                            openPlaylistTracks = withContext(Dispatchers.IO) {
                                if (browseId == "VLLM" && likedTracks.isNotEmpty()) likedTracks
                                else innerTube.fetchPlaylistTracks(browseId)
                            }
                            isLoadingPlaylist = false
                        }
                    },
                    onBackFromPlaylist = { openPlaylistTitle = null },
                    onPlayTrack = ::playTrack
                )

                else -> ReplayAndSettingsScreen(
                    isSignedIn = isSignedIn,
                    rustStatus = rustCore.statusText,
                    replaySummary = replaySummary,
                    songReactiveBackdrop = songReactiveBackdrop,
                    isPrivateSession = isPrivateSession,
                    accent = activeAccent,
                    onToggleSongReactive = { songReactiveBackdrop = it },
                    onTogglePrivateSession = { isPrivateSession = it },
                    onSignIn = { showLoginDialog = true },
                    onSignOut = {
                        authStore.clear()
                        isSignedIn = false
                        libraryPlaylists = emptyList()
                        likedTracks = emptyList()
                        likedTrackIds = emptySet()
                        loadHome()
                    },
                    onOpenAudioLabs = { showAudioLabsDialog = true },
                    onRefreshReplay = ::loadReplay
                )
            }
        }

        // Layer 2: Floating Liquid Glass Mini Player Bar + Floating Liquid Glass Bottom Tab Capsule
        CompositionLocalProvider(LocalKresBackdrop provides mainBackdrop) {
            Column(
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .fillMaxWidth()
                    .navigationBarsPadding()
                    .padding(horizontal = 12.dp, vertical = 10.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                if (currentTrack != null) {
                    var dragOffsetX by remember { mutableFloatStateOf(0f) }
                    val animatedOffsetX by animateFloatAsState(
                        targetValue = dragOffsetX,
                        animationSpec = spring(dampingRatio = 0.72f, stiffness = 420f),
                        label = "miniSwipeX"
                    )

                    Column(
                        modifier = Modifier
                            .offset { IntOffset(animatedOffsetX.roundToInt(), 0) }
                            .fillMaxWidth()
                            .kresLiquidGlass(
                                shape = RoundedCornerShape(24.dp),
                                tint = palette.subtleGlassTint,
                                fillAlpha = 0.44f,
                                blurRadius = 16.dp,
                                refractionHeight = 12.dp,
                                refractionAmount = 24.dp,
                                useLensBackdrop = true
                            )
                            .pointerInput(currentTrack.id) {
                                detectHorizontalDragGestures(
                                    onDragEnd = {
                                        if (dragOffsetX < -95f) {
                                            haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                                            playNext()
                                        } else if (dragOffsetX > 95f) {
                                            haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                                            playPrevious()
                                        }
                                        dragOffsetX = 0f
                                    },
                                    onDragCancel = { dragOffsetX = 0f },
                                    onHorizontalDrag = { _, dragAmount ->
                                        dragOffsetX = (dragOffsetX + dragAmount * 0.65f).coerceIn(-160f, 160f)
                                    }
                                )
                            }
                            .clickable {
                                haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                isNowPlayingExpanded = true
                            }
                    ) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 12.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            NetworkArtwork(
                                url = currentTrack.artworkUrl,
                                modifier = Modifier.size(44.dp).clip(RoundedCornerShape(10.dp))
                            )
                            Spacer(Modifier.width(12.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = currentTrack.title,
                                    color = Color.White,
                                    fontWeight = FontWeight.Bold,
                                    fontSize = 14.sp,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )
                                Text(
                                    text = currentTrack.artist,
                                    color = KresColors.SecondaryText,
                                    fontSize = 12.sp,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )
                            }
                            Box(
                                modifier = Modifier
                                    .size(38.dp)
                                    .clip(CircleShape)
                                    .background(activeAccent)
                                    .clickable {
                                        haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                        val p = controller ?: return@clickable
                                        if (p.isPlaying) p.pause() else p.play()
                                    },
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(
                                    imageVector = if (isPlaying) Icons.Rounded.Pause else Icons.Rounded.PlayArrow,
                                    contentDescription = if (isPlaying) "Pause" else "Play",
                                    tint = Color.White,
                                    modifier = Modifier.size(22.dp)
                                )
                            }
                            IconButton(onClick = {
                                haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                playNext()
                            }) {
                                Icon(Icons.Rounded.SkipNext, contentDescription = "Next", tint = Color.White)
                            }
                        }
                        if (durationMs > 0L) {
                            LinearProgressIndicator(
                                progress = { (positionMs.toFloat() / durationMs.toFloat()).coerceIn(0f, 1f) },
                                modifier = Modifier.fillMaxWidth().height(2.5.dp),
                                color = activeAccent,
                                trackColor = Color.White.copy(alpha = 0.14f)
                            )
                        }
                    }
                }

                // Floating Liquid Glass Bottom Tab Capsule (Kyant0/AndroidLiquidGlass lens refraction)
                val navItems = listOf(
                    Triple(0, "Home", Icons.Rounded.Home),
                    Triple(1, "Explore", Icons.Rounded.Explore),
                    Triple(2, "Search", Icons.Rounded.Search),
                    Triple(3, "Library", Icons.Rounded.LibraryMusic),
                    Triple(4, "More", Icons.Rounded.Settings)
                )
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .kresLiquidGlass(
                            shape = RoundedCornerShape(32.dp),
                            tint = if (currentTrack != null && songReactiveBackdrop) palette.subtleGlassTint else null,
                            fillAlpha = 0.42f,
                            blurRadius = 18.dp,
                            refractionHeight = 14.dp,
                            refractionAmount = 26.dp,
                            useLensBackdrop = true
                        )
                        .padding(horizontal = 6.dp, vertical = 6.dp),
                    horizontalArrangement = Arrangement.SpaceEvenly,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    navItems.forEach { (idx, label, icon) ->
                        val selected = selectedTab == idx
                        Column(
                            modifier = Modifier
                                .weight(1f)
                                .clip(RoundedCornerShape(24.dp))
                                .background(if (selected) activeAccent.copy(alpha = 0.24f) else Color.Transparent)
                                .clickable {
                                    if (selectedTab != idx) {
                                        haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                        selectedTab = idx
                                    }
                                }
                                .padding(vertical = 7.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(2.dp)
                        ) {
                            Icon(
                                imageVector = icon,
                                contentDescription = label,
                                tint = if (selected) activeAccent else Color.White.copy(alpha = 0.72f),
                                modifier = Modifier.size(21.dp)
                            )
                            Text(
                                text = label,
                                fontSize = 10.sp,
                                fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                                color = if (selected) Color.White else Color.White.copy(alpha = 0.65f)
                            )
                        }
                    }
                }
            }
        }

        // Full-Screen Immersive Now Playing Overlay
        AnimatedVisibility(
            visible = isNowPlayingExpanded,
            enter = slideInVertically(initialOffsetY = { it / 2 }) + fadeIn(tween(240)),
            exit = slideOutVertically(targetOffsetY = { it / 2 }) + fadeOut(tween(200))
        ) {
            ImmersiveNowPlayingOverlay(
                track = currentTrack,
                palette = palette,
                streamInfo = currentStream,
                isPlaying = isPlaying,
                isLoading = isLoadingTrack,
                isLiked = currentTrack != null && likedTrackIds.contains(currentTrack.id),
                isShuffle = isShuffle,
                repeatMode = repeatMode,
                positionMs = positionMs,
                durationMs = durationMs,
                errorMessage = errorMessage,
                lyrics = currentLyrics,
                isLoadingLyrics = isLoadingLyrics,
                queue = queue,
                currentIndex = currentIndex,
                onCollapse = { isNowPlayingExpanded = false },
                onTogglePlayPause = {
                    val p = controller ?: return@ImmersiveNowPlayingOverlay
                    if (p.isPlaying) p.pause() else p.play()
                },
                onPrevious = ::playPrevious,
                onNext = ::playNext,
                onToggleLike = {
                    val t = currentTrack ?: return@ImmersiveNowPlayingOverlay
                    if (!isSignedIn) {
                        showLoginDialog = true
                        return@ImmersiveNowPlayingOverlay
                    }
                    val nextLiked = !likedTrackIds.contains(t.id)
                    likedTrackIds = if (nextLiked) likedTrackIds + t.id else likedTrackIds - t.id
                    scope.launch(Dispatchers.IO) { innerTube.setLikeStatus(t.id, nextLiked) }
                },
                onToggleShuffle = { isShuffle = !isShuffle },
                onCycleRepeat = { repeatMode = (repeatMode + 1) % 3 },
                onSeek = { targetMs ->
                    controller?.seekTo(targetMs)
                    positionMs = targetMs
                },
                onSelectQueueIndex = { idx ->
                    queue.getOrNull(idx)?.let { playTrack(it, queue) }
                },
                onRefreshLyrics = { currentTrack?.let(::loadLyricsFor) },
                onSpeedChanged = { spd ->
                    controller?.playbackParameters = PlaybackParameters(spd)
                }
            )
        }

        if (showLoginDialog) {
            YouTubeLoginDialog(
                accent = activeAccent,
                onDismiss = { showLoginDialog = false },
                onCookieCaptured = { cookie ->
                    authStore.saveCookie(cookie)
                    isSignedIn = authStore.isSignedIn()
                    showLoginDialog = false
                    loadHome()
                    loadLibrary()
                }
            )
        }

        if (showAudioLabsDialog) {
            AudioLabsDialog(
                accent = activeAccent,
                onDismiss = { showAudioLabsDialog = false },
                onSpeedChanged = { spd ->
                    controller?.playbackParameters = PlaybackParameters(spd)
                }
            )
        }
    }
}
