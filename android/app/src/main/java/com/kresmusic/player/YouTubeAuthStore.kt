package com.kresmusic.player

import android.annotation.SuppressLint
import android.content.Context
import android.webkit.CookieManager
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import java.security.MessageDigest

/**
 * Stores YouTube Music session cookies and generates `SAPISIDHASH` authorization headers
 * matching macOS `YouTubeAuthManager.swift`.
 */
class YouTubeAuthStore(context: Context) {
    private val prefs = context.getSharedPreferences("kres_auth", Context.MODE_PRIVATE)

    fun loadCookie(): String? = prefs.getString("yt_cookie", null)?.takeIf { it.isNotBlank() }

    fun saveCookie(cookie: String) {
        prefs.edit().putString("yt_cookie", cookie.trim()).apply()
    }

    fun clear() {
        prefs.edit().remove("yt_cookie").apply()
        runCatching {
            CookieManager.getInstance().removeAllCookies(null)
            CookieManager.getInstance().flush()
        }
    }

    fun isSignedIn(): Boolean {
        val cookie = loadCookie() ?: return false
        return extractSapisid(cookie) != null
    }

    fun authHeaders(origin: String = "https://music.youtube.com"): Map<String, String> {
        val cookie = loadCookie() ?: return emptyMap()
        val sapisid = extractSapisid(cookie) ?: return emptyMap()
        val ts = System.currentTimeMillis() / 1000L
        val hash = sha1Hex("$ts $sapisid $origin")
        return mapOf(
            "Cookie" to cookie,
            "Authorization" to "SAPISIDHASH ${ts}_${hash}",
            "X-Origin" to origin,
            "Origin" to origin,
            "Referer" to "$origin/",
            "X-Goog-AuthUser" to "0"
        )
    }

    private fun extractSapisid(cookieHeader: String): String? {
        val map = cookieHeader.split(";")
            .mapNotNull { part ->
                val idx = part.indexOf('=')
                if (idx <= 0) null else part.substring(0, idx).trim() to part.substring(idx + 1).trim()
            }
            .toMap()
        return map["__Secure-3PAPISID"] ?: map["SAPISID"] ?: map["__Secure-1PAPISID"]
    }

    private fun sha1Hex(input: String): String {
        val digest = MessageDigest.getInstance("SHA-1").digest(input.toByteArray(Charsets.UTF_8))
        return digest.joinToString("") { "%02x".format(it) }
    }
}

@SuppressLint("SetJavaScriptEnabled")
@Composable
fun YouTubeLoginDialog(
    accent: Color,
    onDismiss: () -> Unit,
    onCookieCaptured: (String) -> Unit
) {
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .background(KresColors.BaseBackground)
                .statusBarsPadding()
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 12.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    IconButton(onClick = onDismiss) {
                        Icon(Icons.Rounded.Close, contentDescription = "Close", tint = Color.White)
                    }
                    Text(
                        text = "Sign in to YouTube Music",
                        style = MaterialTheme.typography.titleMedium,
                        fontWeight = FontWeight.SemiBold,
                        color = Color.White
                    )
                }
                Button(
                    onClick = {
                        val cm = CookieManager.getInstance()
                        val ytMusic = cm.getCookie("https://music.youtube.com").orEmpty()
                        val ytMain = cm.getCookie("https://www.youtube.com").orEmpty()
                        val merged = listOf(ytMusic, ytMain).filter { it.isNotBlank() }.joinToString("; ")
                        if (merged.contains("SAPISID=")) {
                            onCookieCaptured(merged)
                        }
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = accent, contentColor = Color.Black)
                ) {
                    Text("Done", fontWeight = FontWeight.Bold)
                }
            }

            AndroidView(
                modifier = Modifier.fillMaxSize(),
                factory = { ctx ->
                    WebView(ctx).apply {
                        CookieManager.getInstance().setAcceptCookie(true)
                        CookieManager.getInstance().setAcceptThirdPartyCookies(this, true)
                        settings.javaScriptEnabled = true
                        settings.domStorageEnabled = true
                        settings.userAgentString =
                            "Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/133.0.0.0 Mobile Safari/537.36"
                        webViewClient = object : WebViewClient() {
                            override fun shouldOverrideUrlLoading(view: WebView?, request: WebResourceRequest?): Boolean {
                                return false
                            }

                            override fun onPageFinished(view: WebView?, url: String?) {
                                super.onPageFinished(view, url)
                                if (url != null && url.startsWith("https://music.youtube.com")) {
                                    val cookie = CookieManager.getInstance().getCookie("https://music.youtube.com").orEmpty()
                                    if (cookie.contains("__Secure-3PAPISID=") || cookie.contains("SAPISID=")) {
                                        onCookieCaptured(cookie)
                                    }
                                }
                            }
                        }
                        loadUrl("https://accounts.google.com/ServiceLogin?service=youtube&continue=https%3A%2F%2Fmusic.youtube.com%2F")
                    }
                }
            )
        }
    }
}
