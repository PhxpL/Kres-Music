package com.kresmusic.player

import android.graphics.Bitmap
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.kyant.backdrop.Backdrop
import com.kyant.backdrop.drawBackdrop
import com.kyant.backdrop.effects.blur
import com.kyant.backdrop.effects.lens
import com.kyant.backdrop.effects.vibrancy
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * Provides the active `Kyant0/AndroidLiquidGlass` [Backdrop] to descendant glass surfaces.
 */
val LocalKresBackdrop = compositionLocalOf<Backdrop?> { null }

/**
 * Song-reactive color palette mirroring macOS `ArtworkPalette.swift` + `ArtworkMeshBackdrop.swift`.
 */
data class KresPalette(
    val accent: Color,
    val secondaryAccent: Color,
    val deepTint: Color,
    val subtleGlassTint: Color
) {
    companion object {
        val Default = KresPalette(
            accent = Color(0xFFFA2D48),
            secondaryAccent = Color(0xFF5E5CE6),
            deepTint = Color(0xFF14151C),
            subtleGlassTint = Color(0x26FFFFFF)
        )

        /**
         * Fast pure-Kotlin dominant color extraction from album art (downsampled grid),
         * avoiding external Palette dependency issues while keeping vibrant accent & deep wash.
         */
        fun extract(bitmap: Bitmap?): KresPalette {
            if (bitmap == null || bitmap.width <= 0 || bitmap.height <= 0) return Default
            val w = bitmap.width
            val h = bitmap.height
            val stepX = max(1, w / 20)
            val stepY = max(1, h / 20)

            var bestSatScore = -1f
            var bestR = 250
            var bestG = 45
            var bestB = 72

            var sumR = 0L
            var sumG = 0L
            var sumB = 0L
            var count = 0L

            var y = 0
            while (y < h) {
                var x = 0
                while (x < w) {
                    val px = bitmap.getPixel(x, y)
                    val r = (px shr 16) and 0xFF
                    val g = (px shr 8) and 0xFF
                    val b = px and 0xFF
                    sumR += r
                    sumG += g
                    sumB += b
                    count++

                    val rf = r / 255f
                    val gf = g / 255f
                    val bf = b / 255f
                    val cMax = max(rf, max(gf, bf))
                    val cMin = min(rf, min(gf, bf))
                    val delta = cMax - cMin
                    val sat = if (cMax == 0f) 0f else delta / cMax
                    val lum = 0.299f * rf + 0.587f * gf + 0.114f * bf
                    // Favor rich, legible mid-bright colors just like macOS ArtworkColorExtractor.
                    val score = sat * (1f - abs(lum - 0.52f) * 1.4f)
                    if (score > bestSatScore && lum > 0.18f && lum < 0.88f) {
                        bestSatScore = score
                        bestR = r
                        bestG = g
                        bestB = b
                    }
                    x += stepX
                }
                y += stepY
            }

            if (count == 0L) return Default
            val avgR = (sumR / count).toInt().coerceIn(14, 210)
            val avgG = (sumG / count).toInt().coerceIn(14, 210)
            val avgB = (sumB / count).toInt().coerceIn(14, 210)

            val accent = if (bestSatScore > 0.14f) {
                Color(bestR, bestG, bestB)
            } else {
                Color(
                    (avgR + 50).coerceAtMost(240),
                    (avgG + 40).coerceAtMost(240),
                    (avgB + 45).coerceAtMost(240)
                )
            }
            val secondary = Color(
                ((avgR * 0.7f + bestR * 0.3f).toInt()).coerceIn(24, 220),
                ((avgG * 0.7f + bestG * 0.3f).toInt()).coerceIn(24, 220),
                ((avgB * 0.7f + bestB * 0.3f).toInt()).coerceIn(24, 220)
            )
            val deep = Color(
                (avgR * 0.28f).toInt().coerceIn(10, 56),
                (avgG * 0.28f).toInt().coerceIn(10, 56),
                (avgB * 0.28f).toInt().coerceIn(12, 62)
            )
            return KresPalette(
                accent = accent,
                secondaryAccent = secondary,
                deepTint = deep,
                subtleGlassTint = accent.copy(alpha = 0.22f)
            )
        }
    }
}

object KresColors {
    val BaseBackground = Color(0xFF0A0B0F)
    val GlassFill = Color(0xFF1A1C24).copy(alpha = 0.62f)
    val HairlineTop = Color.White.copy(alpha = 0.26f)
    val HairlineMid = Color.White.copy(alpha = 0.08f)
    val HairlineBottom = Color.White.copy(alpha = 0.16f)
    val SecondaryText = Color.White.copy(alpha = 0.66f)
}

/**
 * Real Liquid Glass surface powered by `Kyant0/AndroidLiquidGlass` (`vibrancy + blur + lens`),
 * with a clean translucent fallback when no [Backdrop] is in scope.
 */
@Composable
fun Modifier.kresLiquidGlass(
    shape: Shape = RoundedCornerShape(20.dp),
    tint: Color? = null,
    fillAlpha: Float = 0.42f,
    borderWidth: Dp = 0.75.dp,
    blurRadius: Dp = 14.dp,
    refractionHeight: Dp = 10.dp,
    refractionAmount: Dp = 20.dp,
    useLensBackdrop: Boolean = false
): Modifier {
    val backdrop = LocalKresBackdrop.current
    val baseFill = Color(0xFF14161E).copy(alpha = fillAlpha)
    val specularBorder = Brush.linearGradient(
        colors = listOf(
            KresColors.HairlineTop,
            KresColors.HairlineMid,
            KresColors.HairlineBottom
        )
    )
    return if (useLensBackdrop && backdrop != null) {
        this
            .drawBackdrop(
                backdrop = backdrop,
                shape = { shape },
                effects = {
                    vibrancy()
                    blur(blurRadius.toPx())
                    lens(refractionHeight.toPx(), refractionAmount.toPx())
                },
                onDrawSurface = {
                    drawRect(baseFill)
                    if (tint != null) drawRect(tint)
                }
            )
            .border(borderWidth, specularBorder, shape)
    } else {
        this
            .clip(shape)
            .background(baseFill, shape)
            .then(if (tint != null) Modifier.background(tint, shape) else Modifier)
            .border(borderWidth, specularBorder, shape)
    }
}
