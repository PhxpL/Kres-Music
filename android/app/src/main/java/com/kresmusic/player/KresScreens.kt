package com.kresmusic.player

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.AccountCircle
import androidx.compose.material.icons.rounded.BarChart
import androidx.compose.material.icons.rounded.Equalizer
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.MusicNote
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import uniffi.kres_ffi.FfiReplaySummary
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.ConcurrentHashMap

private object ArtworkBitmapCache {
    private val map = ConcurrentHashMap<String, Bitmap>()
    fun get(url: String): Bitmap? = map[url]
    fun put(url: String, bmp: Bitmap) {
        if (map.size > 120) map.clear()
        map[url] = bmp
    }
}

suspend fun loadArtworkBitmap(url: String?): Bitmap? {
    if (url.isNullOrBlank()) return null
    ArtworkBitmapCache.get(url)?.let { return it }
    return withContext(Dispatchers.IO) {
        runCatching {
            val conn = URL(url).openConnection() as HttpURLConnection
            conn.connectTimeout = 5000
            conn.readTimeout = 5000
            conn.inputStream.use { BitmapFactory.decodeStream(it) }
        }.getOrNull()?.also { ArtworkBitmapCache.put(url, it) }
    }
}

@Composable
fun NetworkArtwork(url: String?, modifier: Modifier = Modifier) {
    var bitmap by remember(url) { mutableStateOf(url?.let { ArtworkBitmapCache.get(it) }) }

    LaunchedEffect(url) {
        if (url != null && ArtworkBitmapCache.get(url) == null) {
            bitmap = loadArtworkBitmap(url)
        }
    }

    Box(
        modifier = modifier.background(Color.White.copy(alpha = 0.08f)),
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
                tint = Color.White.copy(alpha = 0.42f),
                modifier = Modifier.size(24.dp)
            )
        }
    }
}

@Composable
fun HomeFeedScreen(
    title: String,
    sections: List<AndroidHomeSection>,
    isLoading: Boolean,
    isSignedIn: Boolean,
    currentTrackId: String?,
    accent: Color,
    onRefresh: () -> Unit,
    onSignInClick: () -> Unit,
    onPlayTrack: (AndroidTrack, List<AndroidTrack>) -> Unit,
    onOpenCard: (AndroidPlaylistCard) -> Unit
) {
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 140.dp),
        verticalArrangement = Arrangement.spacedBy(22.dp)
    ) {
        item {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                Text(
                    text = title,
                    style = MaterialTheme.typography.headlineMedium,
                    fontWeight = FontWeight.Bold,
                    color = Color.White
                )
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    if (!isSignedIn) {
                        Box(
                            modifier = Modifier
                                .kresLiquidGlass(RoundedCornerShape(50), tint = accent.copy(alpha = 0.25f))
                                .clickable(onClick = onSignInClick)
                                .padding(horizontal = 12.dp, vertical = 7.dp)
                        ) {
                            Text("Sign In", color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                        }
                    }
                    Box(
                        modifier = Modifier
                            .size(36.dp)
                            .kresLiquidGlass(CircleShape)
                            .clickable(onClick = onRefresh),
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(Icons.Rounded.Refresh, contentDescription = "Refresh", tint = Color.White, modifier = Modifier.size(18.dp))
                    }
                }
            }
        }

        if (isLoading && sections.isEmpty()) {
            item {
                Box(modifier = Modifier.fillMaxWidth().padding(48.dp), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = accent)
                }
            }
        } else if (sections.isEmpty()) {
            item {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .kresLiquidGlass(RoundedCornerShape(20.dp))
                        .padding(20.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Text("No sections loaded yet", color = Color.White, fontWeight = FontWeight.SemiBold)
                    Text(
                        "Sign in with YouTube Music for your personalized Listen Again, Recaps & Playlists, or tap Refresh.",
                        color = KresColors.SecondaryText,
                        fontSize = 13.sp
                    )
                    Button(
                        onClick = onSignInClick,
                        colors = ButtonDefaults.buttonColors(containerColor = accent, contentColor = Color.White)
                    ) {
                        Text("Sign in to YouTube Music")
                    }
                }
            }
        } else {
            items(sections) { section ->
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text(
                        text = section.title,
                        style = MaterialTheme.typography.titleLarge,
                        fontWeight = FontWeight.Bold,
                        color = Color.White
                    )

                    if (section.tracks.isNotEmpty()) {
                        // Compact vertical song rows (like Mac's Listen Again / Quick Picks)
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            section.tracks.take(8).forEach { track ->
                                TrackListRow(
                                    track = track,
                                    isCurrent = track.id == currentTrackId,
                                    accent = accent,
                                    onClick = { onPlayTrack(track, section.tracks) }
                                )
                            }
                        }
                    }

                    if (section.cards.isNotEmpty()) {
                        // Horizontal square artwork cards (like Mac's Song Mixes / Recaps / Listen Together)
                        LazyRow(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                            items(section.cards) { card ->
                                Column(
                                    modifier = Modifier
                                        .width(146.dp)
                                        .clickable { onOpenCard(card) },
                                    verticalArrangement = Arrangement.spacedBy(6.dp)
                                ) {
                                    NetworkArtwork(
                                        url = card.artworkUrl,
                                        modifier = Modifier
                                            .size(146.dp)
                                            .clip(RoundedCornerShape(14.dp))
                                    )
                                    Text(
                                        text = card.title,
                                        color = Color.White,
                                        fontWeight = FontWeight.SemiBold,
                                        fontSize = 13.sp,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                    if (card.subtitle.isNotBlank()) {
                                        Text(
                                            text = card.subtitle,
                                            color = KresColors.SecondaryText,
                                            fontSize = 11.sp,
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
        }
    }
}

@Composable
fun TrackListRow(
    track: AndroidTrack,
    isCurrent: Boolean,
    accent: Color,
    onClick: () -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .kresLiquidGlass(
                RoundedCornerShape(14.dp),
                tint = if (isCurrent) accent.copy(alpha = 0.26f) else null,
                fillAlpha = if (isCurrent) 0.58f else 0.40f
            )
            .clickable(onClick = onClick)
            .padding(10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        NetworkArtwork(
            url = track.artworkUrl,
            modifier = Modifier.size(48.dp).clip(RoundedCornerShape(10.dp))
        )
        Spacer(Modifier.width(12.dp))
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = track.title,
                color = if (isCurrent) accent else Color.White,
                fontWeight = FontWeight.SemiBold,
                fontSize = 14.sp,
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

@Composable
fun SearchTabScreen(
    query: String,
    onQueryChange: (String) -> Unit,
    onSearch: () -> Unit,
    isSearching: Boolean,
    results: List<AndroidTrack>,
    currentTrackId: String?,
    accent: Color,
    onPlayTrack: (AndroidTrack, List<AndroidTrack>) -> Unit
) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 16.dp, vertical = 12.dp)
    ) {
        Text(
            text = "Search",
            style = MaterialTheme.typography.headlineMedium,
            fontWeight = FontWeight.Bold,
            color = Color.White,
            modifier = Modifier.padding(bottom = 12.dp)
        )

        OutlinedTextField(
            value = query,
            onValueChange = onQueryChange,
            placeholder = { Text("Songs, artists, albums", color = KresColors.SecondaryText) },
            singleLine = true,
            leadingIcon = { Icon(Icons.Rounded.Search, contentDescription = null, tint = Color.White.copy(alpha = 0.7f)) },
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
            keyboardActions = KeyboardActions(onSearch = { onSearch() }),
            shape = RoundedCornerShape(16.dp),
            colors = OutlinedTextFieldDefaults.colors(
                focusedContainerColor = Color.White.copy(alpha = 0.10f),
                unfocusedContainerColor = Color.White.copy(alpha = 0.07f),
                focusedBorderColor = accent,
                unfocusedBorderColor = Color.White.copy(alpha = 0.16f),
                focusedTextColor = Color.White,
                unfocusedTextColor = Color.White
            ),
            modifier = Modifier.fillMaxWidth()
        )

        Spacer(Modifier.height(14.dp))

        if (isSearching) {
            Box(modifier = Modifier.fillMaxWidth().padding(32.dp), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = accent)
            }
        } else {
            LazyColumn(
                contentPadding = PaddingValues(bottom = 140.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                itemsIndexed(results, key = { idx, t -> "${t.id}_$idx" }) { _, track ->
                    TrackListRow(
                        track = track,
                        isCurrent = track.id == currentTrackId,
                        accent = accent,
                        onClick = { onPlayTrack(track, results) }
                    )
                }
            }
        }
    }
}

@Composable
fun LibraryTabScreen(
    isSignedIn: Boolean,
    playlists: List<AndroidPlaylistCard>,
    likedTracks: List<AndroidTrack>,
    selectedPlaylistTitle: String?,
    selectedPlaylistTracks: List<AndroidTrack>,
    isLoading: Boolean,
    currentTrackId: String?,
    accent: Color,
    onSignInClick: () -> Unit,
    onOpenPlaylist: (String, String) -> Unit,
    onBackFromPlaylist: () -> Unit,
    onPlayTrack: (AndroidTrack, List<AndroidTrack>) -> Unit
) {
    if (selectedPlaylistTitle != null) {
        Column(modifier = Modifier.fillMaxSize().padding(horizontal = 16.dp, vertical = 12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(bottom = 12.dp)) {
                IconButton(onClick = onBackFromPlaylist) {
                    Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "Back", tint = Color.White)
                }
                Text(
                    text = selectedPlaylistTitle,
                    style = MaterialTheme.typography.titleLarge,
                    fontWeight = FontWeight.Bold,
                    color = Color.White,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            if (isLoading) {
                Box(modifier = Modifier.fillMaxWidth().padding(32.dp), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = accent)
                }
            } else {
                LazyColumn(
                    contentPadding = PaddingValues(bottom = 140.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    itemsIndexed(selectedPlaylistTracks, key = { idx, t -> "${t.id}_$idx" }) { _, track ->
                        TrackListRow(
                            track = track,
                            isCurrent = track.id == currentTrackId,
                            accent = accent,
                            onClick = { onPlayTrack(track, selectedPlaylistTracks) }
                        )
                    }
                }
            }
        }
        return
    }

    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 140.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        item {
            Text(
                text = "Library",
                style = MaterialTheme.typography.headlineMedium,
                fontWeight = FontWeight.Bold,
                color = Color.White
            )
        }

        if (!isSignedIn) {
            item {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .kresLiquidGlass(RoundedCornerShape(20.dp))
                        .padding(20.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Text("Sync your YouTube Music library", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 16.sp)
                    Text(
                        "Sign in to access your Liked Music and personal playlists — just like on KresMusic for Mac.",
                        color = KresColors.SecondaryText,
                        fontSize = 13.sp
                    )
                    Button(
                        onClick = onSignInClick,
                        colors = ButtonDefaults.buttonColors(containerColor = accent, contentColor = Color.White)
                    ) {
                        Text("Sign in with Google")
                    }
                }
            }
        } else {
            item {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .kresLiquidGlass(RoundedCornerShape(16.dp), tint = accent.copy(alpha = 0.24f))
                        .clickable { onOpenPlaylist("VLLM", "Liked Music") }
                        .padding(14.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Box(
                        modifier = Modifier.size(48.dp).clip(RoundedCornerShape(12.dp)).background(accent),
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(Icons.Rounded.Favorite, contentDescription = null, tint = Color.White)
                    }
                    Spacer(Modifier.width(12.dp))
                    Column {
                        Text("Liked Music", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 15.sp)
                        Text("${likedTracks.size} synced songs", color = KresColors.SecondaryText, fontSize = 12.sp)
                    }
                }
            }

            if (isLoading && playlists.isEmpty()) {
                item {
                    Box(modifier = Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(color = accent)
                    }
                }
            } else {
                items(playlists) { pl ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .kresLiquidGlass(RoundedCornerShape(14.dp), fillAlpha = 0.40f)
                            .clickable { onOpenPlaylist(pl.browseId, pl.title) }
                            .padding(10.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        NetworkArtwork(
                            url = pl.artworkUrl,
                            modifier = Modifier.size(50.dp).clip(RoundedCornerShape(10.dp))
                        )
                        Spacer(Modifier.width(12.dp))
                        Column(modifier = Modifier.weight(1f)) {
                            Text(pl.title, color = Color.White, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            if (pl.subtitle.isNotBlank()) {
                                Text(pl.subtitle, color = KresColors.SecondaryText, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun ReplayAndSettingsScreen(
    isSignedIn: Boolean,
    rustStatus: String,
    replaySummary: FfiReplaySummary?,
    songReactiveBackdrop: Boolean,
    isPrivateSession: Boolean,
    accent: Color,
    onToggleSongReactive: (Boolean) -> Unit,
    onTogglePrivateSession: (Boolean) -> Unit,
    onSignIn: () -> Unit,
    onSignOut: () -> Unit,
    onOpenAudioLabs: () -> Unit,
    onRefreshReplay: () -> Unit
) {
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 140.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp)
    ) {
        item {
            Text(
                text = "Replay & Settings",
                style = MaterialTheme.typography.headlineMedium,
                fontWeight = FontWeight.Bold,
                color = Color.White
            )
        }

        // Account Card
        item {
            Column(
                modifier = Modifier.fillMaxWidth().kresLiquidGlass(RoundedCornerShape(18.dp)).padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Icon(Icons.Rounded.AccountCircle, contentDescription = null, tint = accent, modifier = Modifier.size(32.dp))
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            if (isSignedIn) "YouTube Music Connected" else "Browsing as Guest",
                            color = Color.White,
                            fontWeight = FontWeight.Bold
                        )
                        Text(
                            if (isSignedIn) "Home feed, Liked Music & playlists synced" else "Sign in to sync your account",
                            color = KresColors.SecondaryText,
                            fontSize = 12.sp
                        )
                    }
                    if (isSignedIn) {
                        OutlinedButton(onClick = onSignOut) { Text("Sign Out", color = Color(0xFFFCA5A5)) }
                    } else {
                        Button(
                            onClick = onSignIn,
                            colors = ButtonDefaults.buttonColors(containerColor = accent, contentColor = Color.White)
                        ) { Text("Sign In") }
                    }
                }
            }
        }

        // Replay Stats (from shared Rust kres-stats SQLite)
        item {
            Column(
                modifier = Modifier.fillMaxWidth().kresLiquidGlass(RoundedCornerShape(18.dp)).padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Icon(Icons.Rounded.BarChart, contentDescription = null, tint = accent)
                        Text("Replay (Last 30 Days)", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 16.sp)
                    }
                    IconButton(onClick = onRefreshReplay) {
                        Icon(Icons.Rounded.Refresh, contentDescription = "Refresh", tint = Color.White.copy(alpha = 0.8f))
                    }
                }

                val summary = replaySummary
                if (summary == null || summary.totalPlays == 0u) {
                    Text("Play songs for 30+ seconds to populate your Rust SQLite Replay stats.", color = KresColors.SecondaryText, fontSize = 13.sp)
                } else {
                    Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                        Column {
                            Text("${summary.totalPlays}", color = accent, fontWeight = FontWeight.Bold, fontSize = 22.sp)
                            Text("Plays", color = KresColors.SecondaryText, fontSize = 11.sp)
                        }
                        Column {
                            Text("${summary.totalMinutes}", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 22.sp)
                            Text("Minutes", color = KresColors.SecondaryText, fontSize = 11.sp)
                        }
                    }
                    summary.topTracks.take(5).forEach { entry ->
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                            Text(entry.label, color = Color.White, fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                            Text("${entry.playCount} plays", color = KresColors.SecondaryText, fontSize = 12.sp)
                        }
                    }
                }
            }
        }

        // Appearance & Audio Labs
        item {
            Column(
                modifier = Modifier.fillMaxWidth().kresLiquidGlass(RoundedCornerShape(18.dp)).padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text("Song-Reactive Backdrop", color = Color.White, fontWeight = FontWeight.Medium)
                        Text("Shift background wash to match the current album art", color = KresColors.SecondaryText, fontSize = 12.sp)
                    }
                    Switch(
                        checked = songReactiveBackdrop,
                        onCheckedChange = onToggleSongReactive,
                        colors = SwitchDefaults.colors(checkedThumbColor = Color.White, checkedTrackColor = accent)
                    )
                }

                Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text("Private Session", color = Color.White, fontWeight = FontWeight.Medium)
                        Text("Pause Replay listening history recording", color = KresColors.SecondaryText, fontSize = 12.sp)
                    }
                    Switch(
                        checked = isPrivateSession,
                        onCheckedChange = onTogglePrivateSession,
                        colors = SwitchDefaults.colors(checkedThumbColor = Color.White, checkedTrackColor = accent)
                    )
                }

                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(12.dp))
                        .background(Color.White.copy(alpha = 0.08f))
                        .clickable(onClick = onOpenAudioLabs)
                        .padding(12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Icon(Icons.Rounded.Equalizer, contentDescription = null, tint = accent)
                        Column {
                            Text("Audio Labs (EQ, Bass & Speed)", color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
                            Text(
                                if (AudioLabsController.eqEnabled) "Active · ${AudioLabsController.preset.label}" else "Tap to configure",
                                color = KresColors.SecondaryText,
                                fontSize = 12.sp
                            )
                        }
                    }
                }

                Text(
                    text = "Rust Core: $rustStatus",
                    color = KresColors.SecondaryText,
                    fontSize = 11.sp
                )
            }
        }
    }
}
