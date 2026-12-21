package com.kresmusic.player

import android.media.audiofx.BassBoost
import android.media.audiofx.Equalizer
import androidx.annotation.OptIn
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService

enum class AndroidEqPreset(val label: String, val gainsMb: List<Short>) {
    FLAT("Flat", listOf(0, 0, 0, 0, 0)),
    BASS_BOOST("Bass Boost", listOf(600, 400, 0, 150, 200)),
    VOCAL("Vocal", listOf(-200, 150, 450, 300, 0)),
    ELECTRONIC("Electronic", listOf(500, 200, -100, 350, 450)),
    ACOUSTIC("Acoustic", listOf(200, 150, 200, 250, 150)),
    LATE_NIGHT("Late Night", listOf(300, 150, -100, 150, 200))
}

/**
 * Shared Android Audio Labs controller applying real-time Equalizer, BassBoost, and Speed
 * to `PlaybackService`'s ExoPlayer audio session.
 */
object AudioLabsController {
    @Volatile
    private var equalizer: Equalizer? = null

    @Volatile
    private var bassBoost: BassBoost? = null

    @Volatile
    var eqEnabled: Boolean = false
        private set

    @Volatile
    var preset: AndroidEqPreset = AndroidEqPreset.FLAT
        private set

    @Volatile
    var bassStrength: Float = 0f // 0..1
        private set

    @Volatile
    var playbackSpeed: Float = 1.0f
        private set

    fun attachToSession(audioSessionId: Int) {
        releaseEffects()
        if (audioSessionId == C.AUDIO_SESSION_ID_UNSET || audioSessionId <= 0) return
        runCatching {
            equalizer = Equalizer(0, audioSessionId).apply { enabled = eqEnabled }
            bassBoost = BassBoost(0, audioSessionId).apply { enabled = eqEnabled && bassStrength > 0.05f }
            applyCurrentSettings()
        }
    }

    fun update(
        enabled: Boolean = eqEnabled,
        newPreset: AndroidEqPreset = preset,
        newBass: Float = bassStrength,
        newSpeed: Float = playbackSpeed,
        player: ExoPlayer? = null
    ) {
        eqEnabled = enabled
        preset = newPreset
        bassStrength = newBass.coerceIn(0f, 1f)
        playbackSpeed = newSpeed.coerceIn(0.5f, 2.0f)
        applyCurrentSettings()
        player?.playbackParameters = PlaybackParameters(playbackSpeed)
    }

    private fun applyCurrentSettings() {
        runCatching {
            equalizer?.let { eq ->
                eq.enabled = eqEnabled
                if (eqEnabled) {
                    val bands = eq.numberOfBands.toInt()
                    val range = eq.bandLevelRange
                    val minMb = range[0].toInt()
                    val maxMb = range[1].toInt()
                    for (b in 0 until bands) {
                        val mappedIdx = ((b.toFloat() / maxOf(1, bands - 1)) * (preset.gainsMb.size - 1)).toInt()
                            .coerceIn(0, preset.gainsMb.lastIndex)
                        val target = preset.gainsMb[mappedIdx].toInt().coerceIn(minMb, maxMb).toShort()
                        eq.setBandLevel(b.toShort(), target)
                    }
                }
            }
            bassBoost?.let { bb ->
                bb.enabled = eqEnabled && bassStrength > 0.05f
                if (bb.enabled) {
                    bb.setStrength((bassStrength * 1000f).toInt().coerceIn(0, 1000).toShort())
                }
            }
        }
    }

    fun releaseEffects() {
        runCatching { equalizer?.release() }
        runCatching { bassBoost?.release() }
        equalizer = null
        bassBoost = null
    }
}

/**
 * Foreground Media3 service for background playback, lock-screen controls,
 * Bluetooth/headset media commands, and real-time Audio Labs DSP.
 */
class PlaybackService : MediaSessionService() {
    private var mediaSession: MediaSession? = null

    @OptIn(UnstableApi::class)
    override fun onCreate() {
        super.onCreate()
        val audioAttributes = AudioAttributes.Builder()
            .setUsage(C.USAGE_MEDIA)
            .setContentType(C.AUDIO_CONTENT_TYPE_MUSIC)
            .build()
        val player = ExoPlayer.Builder(this)
            .setAudioAttributes(audioAttributes, true)
            .setHandleAudioBecomingNoisy(true)
            .build()
        AudioLabsController.attachToSession(player.audioSessionId)
        mediaSession = MediaSession.Builder(this, player).build()
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaSession? {
        return mediaSession
    }

    override fun onDestroy() {
        AudioLabsController.releaseEffects()
        mediaSession?.run {
            player.release()
            release()
            mediaSession = null
        }
        super.onDestroy()
    }
}
