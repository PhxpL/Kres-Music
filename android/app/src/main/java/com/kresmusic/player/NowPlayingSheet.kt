package com.kresmusic.player

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectVerticalDragGestures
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
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Equalizer
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.FavoriteBorder
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.MusicNote
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.QueueMusic
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Repeat
import androidx.compose.material.icons.rounded.RepeatOne
import androidx.compose.material.icons.rounded.Shuffle
import androidx.compose.material.icons.rounded.SkipNext
import androidx.compose.material.icons.rounded.SkipPrevious
import androidx.compose.material.icons.rounded.Subtitles
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.kyant.backdrop.backdrops.layerBackdrop
import com.kyant.backdrop.backdrops.rememberLayerBackdrop
import uniffi.kres_ffi.FfiLyricsDocument
import kotlin.math.roundToInt

enum class NowPlayingTab { PLAYER, LYRICS, QUEUE }

/**
 * Full-screen Immersive Now Playing mirroring macOS `ImmersiveNowPlayingView.swift`:
 * song-reactive gradient backdrop, Player / Word-Synced Lyrics / Queue pill switcher,
 * and Audio Labs EQ + Speed modal.
 */
@Composable
fun ImmersiveNowPlayingOverlay(
    track: AndroidTrack?,
    palette: KresPalette,
    streamInfo: ResolvedStream?,
    isPlaying: Boolean,
    isLoading: Boolean,
    isLiked: Boolean,
    isShuffle: Boolean,
    repeatMode: Int, // 0=off, 1=all, 2=one
    positionMs: Long,
    durationMs: Long,
    errorMessage: String?,
    lyrics: FfiLyricsDocument?,
    isLoadingLyrics: Boolean,
    queue: List<AndroidTrack>,
    currentIndex: Int,
    onCollapse: () -> Unit,
    onTogglePlayPause: () -> Unit,
    onPrevious: () -> Unit,
    onNext: () -> Unit,
    onToggleLike: () -> Unit,
    onToggleShuffle: () -> Unit,
    onCycleRepeat: () -> Unit,
    onSeek: (Long) -> Unit,
    onSelectQueueIndex: (Int) -> Unit,
    onRefreshLyrics: () -> Unit,
    onSpeedChanged: (Float) -> Unit
) {
    var activeTab by remember { mutableStateOf(NowPlayingTab.PLAYER) }
    var lyricsOffsetSec by remember { mutableDoubleStateOf(0.0) }
    var showAudioLabs by remember { mutableStateOf(false) }

    val animAccent by animateColorAsState(palette.accent, tween(700), label = "npAccent")
    val animSecondary by animateColorAsState(palette.secondaryAccent, tween(700), label = "npSecondary")
    val animDeep by animateColorAsState(palette.deepTint, tween(700), label = "npDeep")
    val haptics = LocalHapticFeedback.current
    val npBackdrop = rememberLayerBackdrop()
    var dismissOffsetY by remember { mutableFloatStateOf(0f) }
    val animDismissY by animateFloatAsState(
        targetValue = dismissOffsetY,
        animationSpec = spring(dampingRatio = 0.78f, stiffness = 420f),
        label = "npDismissY"
    )
    val dismissScale = (1f - (animDismissY / 2400f)).coerceIn(0.92f, 1f)

    Box(
        modifier = Modifier
            .fillMaxSize()
            .graphicsLayer {
                translationY = animDismissY
                scaleX = dismissScale
                scaleY = dismissScale
            }
            .pointerInput(activeTab) {
                if (activeTab == NowPlayingTab.PLAYER) {
                    detectVerticalDragGestures(
                        onDragEnd = {
                            if (dismissOffsetY > 180f) {
                                haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                                onCollapse()
                            }
                            dismissOffsetY = 0f
                        },
                        onDragCancel = { dismissOffsetY = 0f },
                        onVerticalDrag = { _, dragAmount ->
                            dismissOffsetY = (dismissOffsetY + dragAmount).coerceAtLeast(0f)
                        }
                    )
                }
            }
    ) {
        // Song-colored ambient backdrop sampled by Kyant0 Liquid Glass controls
        Box(
            modifier = Modifier
                .fillMaxSize()
                .layerBackdrop(npBackdrop)
                .background(
                    Brush.verticalGradient(
                        colors = listOf(
                            animAccent.copy(alpha = 0.46f),
                            animDeep.copy(alpha = 0.94f),
                            animSecondary.copy(alpha = 0.34f),
                            Color(0xFF090A0E)
                        )
                    )
                )
                .background(Color.Black.copy(alpha = 0.24f))
        )

        CompositionLocalProvider(LocalKresBackdrop provides npBackdrop) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .statusBarsPadding()
                    .navigationBarsPadding()
            ) {
                // Top Liquid Glass Chrome Bar
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween
                ) {
                    Box(
                        modifier = Modifier
                            .size(38.dp)
                            .kresLiquidGlass(CircleShape, tint = palette.subtleGlassTint, useLensBackdrop = true)
                            .clickable(onClick = onCollapse),
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(Icons.Rounded.KeyboardArrowDown, contentDescription = "Minimize", tint = Color.White)
                    }

                    // Segmented Liquid Glass pill: Player | Lyrics | Queue
                    Row(
                        modifier = Modifier
                            .kresLiquidGlass(RoundedCornerShape(50), tint = palette.subtleGlassTint, useLensBackdrop = true)
                            .padding(3.dp),
                        horizontalArrangement = Arrangement.spacedBy(2.dp)
                    ) {
                        listOf(
                            NowPlayingTab.PLAYER to "Player",
                            NowPlayingTab.LYRICS to "Lyrics",
                            NowPlayingTab.QUEUE to "Queue"
                        ).forEach { (tab, label) ->
                            val selected = activeTab == tab
                            Box(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(50))
                                    .background(if (selected) animAccent.copy(alpha = 0.38f) else Color.Transparent)
                                    .clickable {
                                        haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                        activeTab = tab
                                    }
                                    .padding(horizontal = 14.dp, vertical = 6.dp)
                            ) {
                                Text(
                                    text = label,
                                    color = if (selected) Color.White else Color.White.copy(alpha = 0.68f),
                                    fontSize = 12.sp,
                                    fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium
                                )
                            }
                        }
                    }

                    // Audio Labs button
                    Box(
                        modifier = Modifier
                            .size(38.dp)
                            .kresLiquidGlass(
                                CircleShape,
                                tint = if (AudioLabsController.eqEnabled) animAccent.copy(alpha = 0.38f) else palette.subtleGlassTint,
                                useLensBackdrop = true
                            )
                            .clickable { showAudioLabs = true },
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(
                            Icons.Rounded.Equalizer,
                            contentDescription = "Audio Labs",
                            tint = if (AudioLabsController.eqEnabled) animAccent else Color.White
                        )
                    }
                }

            // Stream quality badge
            if (streamInfo != null) {
                Box(
                    modifier = Modifier.fillMaxWidth(),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = "${streamInfo.clientName} · ${streamInfo.bitrateKbps} kbps ${if (streamInfo.isHls) "HLS" else "AAC"}",
                        fontSize = 11.sp,
                        color = Color.White.copy(alpha = 0.72f),
                        modifier = Modifier
                            .kresLiquidGlass(RoundedCornerShape(50), fillAlpha = 0.35f)
                            .padding(horizontal = 12.dp, vertical = 4.dp)
                    )
                }
            }

            // Main content area
            Box(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth()
            ) {
                when (activeTab) {
                    NowPlayingTab.PLAYER -> {
                        PlayerCorePane(
                            track = track,
                            accent = animAccent,
                            palette = palette,
                            isPlaying = isPlaying,
                            isLoading = isLoading,
                            isLiked = isLiked,
                            isShuffle = isShuffle,
                            repeatMode = repeatMode,
                            positionMs = positionMs,
                            durationMs = durationMs,
                            errorMessage = errorMessage,
                            onTogglePlayPause = onTogglePlayPause,
                            onPrevious = onPrevious,
                            onNext = onNext,
                            onToggleLike = onToggleLike,
                            onToggleShuffle = onToggleShuffle,
                            onCycleRepeat = onCycleRepeat,
                            onSeek = onSeek
                        )
                    }

                    NowPlayingTab.LYRICS -> {
                        WordSyncedLyricsPane(
                            lyrics = lyrics,
                            isLoading = isLoadingLyrics,
                            positionMs = positionMs,
                            offsetSec = lyricsOffsetSec,
                            accent = animAccent,
                            onAdjustOffset = { delta -> lyricsOffsetSec = (lyricsOffsetSec + delta).coerceIn(-5.0, 5.0) },
                            onResetOffset = { lyricsOffsetSec = 0.0 },
                            onRefresh = onRefreshLyrics,
                            onSeek = onSeek
                        )
                    }

                    NowPlayingTab.QUEUE -> {
                        QueuePane(
                            queue = queue,
                            currentIndex = currentIndex,
                            accent = animAccent,
                            onSelect = onSelectQueueIndex
                        )
                    }
                }
            }
        }
        }

        if (showAudioLabs) {
            AudioLabsDialog(
                accent = animAccent,
                onDismiss = { showAudioLabs = false },
                onSpeedChanged = onSpeedChanged
            )
        }
    }
}

@Composable
private fun PlayerCorePane(
    track: AndroidTrack?,
    accent: Color,
    palette: KresPalette,
    isPlaying: Boolean,
    isLoading: Boolean,
    isLiked: Boolean,
    isShuffle: Boolean,
    repeatMode: Int,
    positionMs: Long,
    durationMs: Long,
    errorMessage: String?,
    onTogglePlayPause: () -> Unit,
    onPrevious: () -> Unit,
    onNext: () -> Unit,
    onToggleLike: () -> Unit,
    onToggleShuffle: () -> Unit,
    onCycleRepeat: () -> Unit,
    onSeek: (Long) -> Unit
) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 28.dp, vertical = 12.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.SpaceEvenly
    ) {
        if (track == null) {
            Icon(Icons.Rounded.MusicNote, contentDescription = null, tint = Color.White.copy(alpha = 0.35f), modifier = Modifier.size(72.dp))
            Text("Nothing Playing", color = Color.White, style = MaterialTheme.typography.titleLarge)
            return@Column
        }

        val artHaptics = LocalHapticFeedback.current
        var artDragX by remember { mutableFloatStateOf(0f) }
        val animArtX by animateFloatAsState(
            targetValue = artDragX,
            animationSpec = spring(dampingRatio = 0.72f, stiffness = 420f),
            label = "artDragX"
        )
        val artScale by animateFloatAsState(
            targetValue = if (isPlaying) 1.0f else 0.94f,
            animationSpec = spring(dampingRatio = 0.75f, stiffness = 300f),
            label = "artPlayScale"
        )

        NetworkArtwork(
            url = track.artworkUrl,
            modifier = Modifier
                .offset { IntOffset(animArtX.roundToInt(), 0) }
                .graphicsLayer {
                    scaleX = artScale
                    scaleY = artScale
                }
                .fillMaxWidth(0.86f)
                .aspectRatio(1f)
                .clip(RoundedCornerShape(24.dp))
                .pointerInput(track.id) {
                    detectTapGestures(
                        onDoubleTap = {
                            artHaptics.performHapticFeedback(HapticFeedbackType.LongPress)
                            onTogglePlayPause()
                        }
                    )
                }
                .pointerInput(track.id) {
                    detectHorizontalDragGestures(
                        onDragEnd = {
                            if (artDragX < -100f) {
                                artHaptics.performHapticFeedback(HapticFeedbackType.LongPress)
                                onNext()
                            } else if (artDragX > 100f) {
                                artHaptics.performHapticFeedback(HapticFeedbackType.LongPress)
                                onPrevious()
                            }
                            artDragX = 0f
                        },
                        onDragCancel = { artDragX = 0f },
                        onHorizontalDrag = { _, dragAmount ->
                            artDragX = (artDragX + dragAmount * 0.65f).coerceIn(-180f, 180f)
                        }
                    )
                }
        )

        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = track.title,
                    style = MaterialTheme.typography.headlineSmall,
                    fontWeight = FontWeight.Bold,
                    color = Color.White,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Text(
                    text = track.artist,
                    style = MaterialTheme.typography.bodyLarge,
                    color = Color.White.copy(alpha = 0.74f),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            IconButton(onClick = onToggleLike) {
                Icon(
                    imageVector = if (isLiked) Icons.Rounded.Favorite else Icons.Rounded.FavoriteBorder,
                    contentDescription = "Like",
                    tint = if (isLiked) accent else Color.White.copy(alpha = 0.8f)
                )
            }
        }

        if (errorMessage != null) {
            Text(errorMessage, color = Color(0xFFFCA5A5), fontSize = 12.sp, textAlign = TextAlign.Center)
        }

        Column(modifier = Modifier.fillMaxWidth()) {
            val maxVal = durationMs.coerceAtLeast(1L).toFloat()
            Slider(
                value = positionMs.coerceIn(0L, durationMs.coerceAtLeast(1L)).toFloat(),
                onValueChange = { onSeek(it.toLong()) },
                valueRange = 0f..maxVal,
                colors = SliderDefaults.colors(
                    thumbColor = Color.White,
                    activeTrackColor = accent,
                    inactiveTrackColor = Color.White.copy(alpha = 0.22f)
                ),
                modifier = Modifier.fillMaxWidth()
            )
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Text(formatDurationMs(positionMs), color = Color.White.copy(alpha = 0.65f), fontSize = 11.sp)
                Text(formatDurationMs(durationMs), color = Color.White.copy(alpha = 0.65f), fontSize = 11.sp)
            }
        }

        // Liquid Glass transport capsule matching macOS Now Playing (with real Kyant0 lens refraction)
        Row(
            modifier = Modifier
                .kresLiquidGlass(
                    shape = RoundedCornerShape(36.dp),
                    tint = palette.subtleGlassTint,
                    fillAlpha = 0.36f,
                    blurRadius = 16.dp,
                    refractionHeight = 12.dp,
                    refractionAmount = 24.dp,
                    useLensBackdrop = true
                )
                .padding(horizontal = 14.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            IconButton(onClick = onToggleShuffle) {
                Icon(
                    Icons.Rounded.Shuffle,
                    contentDescription = "Shuffle",
                    tint = if (isShuffle) accent else Color.White.copy(alpha = 0.65f)
                )
            }
            IconButton(onClick = onPrevious) {
                Icon(Icons.Rounded.SkipPrevious, contentDescription = "Previous", tint = Color.White, modifier = Modifier.size(32.dp))
            }
            Box(
                modifier = Modifier
                    .size(64.dp)
                    .clip(RoundedCornerShape(20.dp))
                    .background(accent)
                    .clickable(enabled = !isLoading, onClick = onTogglePlayPause),
                contentAlignment = Alignment.Center
            ) {
                if (isLoading) {
                    CircularProgressIndicator(color = Color.White, modifier = Modifier.size(26.dp), strokeWidth = 2.8.dp)
                } else {
                    Icon(
                        imageVector = if (isPlaying) Icons.Rounded.Pause else Icons.Rounded.PlayArrow,
                        contentDescription = if (isPlaying) "Pause" else "Play",
                        tint = Color.White,
                        modifier = Modifier.size(36.dp)
                    )
                }
            }
            IconButton(onClick = onNext) {
                Icon(Icons.Rounded.SkipNext, contentDescription = "Next", tint = Color.White, modifier = Modifier.size(32.dp))
            }
            IconButton(onClick = onCycleRepeat) {
                Icon(
                    imageVector = if (repeatMode == 2) Icons.Rounded.RepeatOne else Icons.Rounded.Repeat,
                    contentDescription = "Repeat",
                    tint = if (repeatMode != 0) accent else Color.White.copy(alpha = 0.65f)
                )
            }
        }
    }
}

@Composable
private fun WordSyncedLyricsPane(
    lyrics: FfiLyricsDocument?,
    isLoading: Boolean,
    positionMs: Long,
    offsetSec: Double,
    accent: Color,
    onAdjustOffset: (Double) -> Unit,
    onResetOffset: () -> Unit,
    onRefresh: () -> Unit,
    onSeek: (Long) -> Unit
) {
    val listState = rememberLazyListState()
    val effectiveMs = (positionMs + (offsetSec * 1000.0).toLong()).coerceAtLeast(0L)
    val lines = lyrics?.lines.orEmpty()

    val activeLineIndex = remember(lines, effectiveMs) {
        var idx = -1
        for (i in lines.indices) {
            if (lines[i].timeMs.toLong() <= effectiveMs) idx = i else break
        }
        idx
    }

    LaunchedEffect(activeLineIndex) {
        if (activeLineIndex >= 0 && activeLineIndex < lines.size) {
            listState.animateScrollToItem((activeLineIndex - 2).coerceAtLeast(0))
        }
    }

    Column(modifier = Modifier.fillMaxSize().padding(horizontal = 20.dp)) {
        if (isLoading) {
            Box(modifier = Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = accent)
            }
        } else if (lines.isEmpty()) {
            Box(modifier = Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Icon(Icons.Rounded.Subtitles, contentDescription = null, tint = Color.White.copy(alpha = 0.4f), modifier = Modifier.size(48.dp))
                    Spacer(Modifier.height(8.dp))
                    Text("No synced lyrics found", color = Color.White.copy(alpha = 0.72f))
                }
            }
        } else {
            LazyColumn(
                state = listState,
                modifier = Modifier.weight(1f).fillMaxWidth(),
                contentPadding = PaddingValues(vertical = 28.dp),
                verticalArrangement = Arrangement.spacedBy(18.dp)
            ) {
                itemsIndexed(lines) { idx, line ->
                    val isActive = idx == activeLineIndex
                    val isPast = idx < activeLineIndex
                    val words = line.words
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .clickable { onSeek(line.timeMs.toLong()) }
                            .padding(vertical = 4.dp, horizontal = 6.dp)
                    ) {
                        if (isActive && words.isNotEmpty()) {
                            val styled = buildAnnotatedString {
                                words.forEachIndexed { wIdx, w ->
                                    val lit = effectiveMs >= w.startMs.toLong()
                                    withStyle(
                                        SpanStyle(
                                            color = if (lit) Color.White else Color.White.copy(alpha = 0.45f),
                                            fontWeight = FontWeight.Bold
                                        )
                                    ) {
                                        append(w.text)
                                        if (wIdx < words.lastIndex && !w.text.endsWith(" ")) append(" ")
                                    }
                                }
                            }
                            Text(text = styled, fontSize = 23.sp, lineHeight = 30.sp)
                        } else {
                            Text(
                                text = line.text,
                                fontSize = if (isActive) 23.sp else 19.sp,
                                lineHeight = if (isActive) 30.sp else 25.sp,
                                fontWeight = if (isActive) FontWeight.Bold else FontWeight.SemiBold,
                                color = when {
                                    isActive -> Color.White
                                    isPast -> Color.White.copy(alpha = 0.42f)
                                    else -> Color.White.copy(alpha = 0.54f)
                                }
                            )
                        }
                    }
                }
            }
        }

        // Bottom lyrics provider & timing offset bar matching macOS
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Row(
                modifier = Modifier
                    .kresLiquidGlass(RoundedCornerShape(50), fillAlpha = 0.45f)
                    .padding(horizontal = 12.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Text(
                    text = lyrics?.let { "${it.provider} · ${it.syncType}" } ?: "Lyrics",
                    color = Color.White.copy(alpha = 0.85f),
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Medium
                )
                Icon(
                    Icons.Rounded.Refresh,
                    contentDescription = "Reload Lyrics",
                    tint = Color.White.copy(alpha = 0.8f),
                    modifier = Modifier.size(16.dp).clickable(onClick = onRefresh)
                )
            }

            Row(
                modifier = Modifier
                    .kresLiquidGlass(RoundedCornerShape(50), fillAlpha = 0.45f)
                    .padding(horizontal = 8.dp, vertical = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Text(
                    "-0.2s",
                    color = Color.White,
                    fontSize = 11.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.clickable { onAdjustOffset(-0.2) }.padding(4.dp)
                )
                Text(
                    "%+.1fs".format(offsetSec),
                    color = accent,
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.clickable(onClick = onResetOffset).padding(4.dp)
                )
                Text(
                    "+0.2s",
                    color = Color.White,
                    fontSize = 11.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.clickable { onAdjustOffset(0.2) }.padding(4.dp)
                )
            }
        }
    }
}

@Composable
private fun QueuePane(
    queue: List<AndroidTrack>,
    currentIndex: Int,
    accent: Color,
    onSelect: (Int) -> Unit
) {
    if (queue.isEmpty()) {
        Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Icon(Icons.Rounded.QueueMusic, contentDescription = null, tint = Color.White.copy(alpha = 0.4f), modifier = Modifier.size(48.dp))
                Spacer(Modifier.height(8.dp))
                Text("Queue is empty", color = Color.White.copy(alpha = 0.7f))
            }
        }
        return
    }
    LazyColumn(
        modifier = Modifier.fillMaxSize().padding(horizontal = 16.dp),
        contentPadding = PaddingValues(vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        itemsIndexed(queue, key = { idx, t -> "${t.id}_$idx" }) { idx, track ->
            val isCurrent = idx == currentIndex
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .kresLiquidGlass(
                        RoundedCornerShape(14.dp),
                        tint = if (isCurrent) accent.copy(alpha = 0.28f) else null,
                        fillAlpha = if (isCurrent) 0.55f else 0.35f
                    )
                    .clickable { onSelect(idx) }
                    .padding(10.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                NetworkArtwork(
                    url = track.artworkUrl,
                    modifier = Modifier.size(46.dp).clip(RoundedCornerShape(10.dp))
                )
                Spacer(Modifier.width(12.dp))
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = track.title,
                        color = if (isCurrent) accent else Color.White,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                    Text(
                        text = track.artist,
                        color = KresColors.SecondaryText,
                        fontSize = 12.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }
        }
    }
}

@Composable
fun AudioLabsDialog(
    accent: Color,
    onDismiss: () -> Unit,
    onSpeedChanged: (Float) -> Unit
) {
    var eqEnabled by remember { mutableStateOf(AudioLabsController.eqEnabled) }
    var preset by remember { mutableStateOf(AudioLabsController.preset) }
    var bass by remember { mutableStateOf(AudioLabsController.bassStrength) }
    var speed by remember { mutableStateOf(AudioLabsController.playbackSpeed) }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(Color.Black.copy(alpha = 0.55f))
                .clickable(onClick = onDismiss),
            contentAlignment = Alignment.BottomCenter
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(16.dp)
                    .kresLiquidGlass(RoundedCornerShape(26.dp), tint = accent.copy(alpha = 0.14f), fillAlpha = 0.88f)
                    .clickable(enabled = false) {}
                    .padding(20.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween
                ) {
                    Column {
                        Text("Audio Labs", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 18.sp)
                        Text("Equalizer, Vibrant Bass & Pitch-Preserved Speed", color = KresColors.SecondaryText, fontSize = 12.sp)
                    }
                    IconButton(onClick = onDismiss) {
                        Icon(Icons.Rounded.Close, contentDescription = "Close", tint = Color.White)
                    }
                }

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween
                ) {
                    Text("Enable Equalizer & Bass Boost", color = Color.White, fontWeight = FontWeight.Medium)
                    Switch(
                        checked = eqEnabled,
                        onCheckedChange = {
                            eqEnabled = it
                            AudioLabsController.update(enabled = it)
                        },
                        colors = SwitchDefaults.colors(checkedThumbColor = Color.White, checkedTrackColor = accent)
                    )
                }

                // EQ Presets
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("EQ Preset", color = KresColors.SecondaryText, fontSize = 12.sp)
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        AndroidEqPreset.entries.take(3).forEach { p ->
                            FilterChip(
                                selected = preset == p,
                                onClick = {
                                    preset = p
                                    eqEnabled = true
                                    AudioLabsController.update(enabled = true, newPreset = p)
                                },
                                label = { Text(p.label, fontSize = 11.sp) },
                                colors = FilterChipDefaults.filterChipColors(
                                    selectedContainerColor = accent.copy(alpha = 0.35f),
                                    selectedLabelColor = Color.White
                                )
                            )
                        }
                    }
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        AndroidEqPreset.entries.drop(3).forEach { p ->
                            FilterChip(
                                selected = preset == p,
                                onClick = {
                                    preset = p
                                    eqEnabled = true
                                    AudioLabsController.update(enabled = true, newPreset = p)
                                },
                                label = { Text(p.label, fontSize = 11.sp) },
                                colors = FilterChipDefaults.filterChipColors(
                                    selectedContainerColor = accent.copy(alpha = 0.35f),
                                    selectedLabelColor = Color.White
                                )
                            )
                        }
                    }
                }

                // Vibrant Bass
                Column {
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                        Text("Vibrant Bass", color = Color.White, fontSize = 13.sp)
                        Text("${(bass * 100).toInt()}%", color = KresColors.SecondaryText, fontSize = 12.sp)
                    }
                    Slider(
                        value = bass,
                        onValueChange = {
                            bass = it
                            AudioLabsController.update(enabled = eqEnabled, newBass = it)
                        },
                        valueRange = 0f..1f,
                        colors = SliderDefaults.colors(thumbColor = Color.White, activeTrackColor = accent)
                    )
                }

                // Playback Speed
                Column {
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                        Text("Playback Speed", color = Color.White, fontSize = 13.sp)
                        Text("%.2fx".format(speed), color = accent, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                    }
                    Slider(
                        value = speed,
                        onValueChange = {
                            speed = it
                            AudioLabsController.update(newSpeed = it)
                            onSpeedChanged(it)
                        },
                        valueRange = 0.5f..2.0f,
                        colors = SliderDefaults.colors(thumbColor = Color.White, activeTrackColor = accent)
                    )
                }
            }
        }
    }
}

fun formatDurationMs(ms: Long): String {
    val totalSec = (ms / 1000L).coerceAtLeast(0L)
    val min = totalSec / 60L
    val sec = totalSec % 60L
    return "%d:%02d".format(min, sec)
}
