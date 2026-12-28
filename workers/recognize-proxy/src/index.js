/**
 * KresMusic Zero-Config Song Recognition Proxy (Cloudflare Worker)
 *
 * Hides your AudD API token in Cloudflare Worker Secrets (`AUDD_API_TOKEN`)
 * so every KresMusic user can recognize songs without entering an API key,
 * even on ad-hoc signed macOS builds where Apple ShazamKit returns error 202.
 *
 * Required Secret:
 *   wrangler secret put AUDD_API_TOKEN
 */

const MAX_UPLOAD_BYTES = 2 * 1024 * 1024; // 2 MB cap (5–6s m4a is ~60–150 KB)
const RATE_LIMIT_MAX_REQUESTS = 8;
const RATE_LIMIT_WINDOW_SECONDS = 60;

// Lightweight per-isolate rate limiter (works on every Cloudflare Free plan with zero extra KV cost).
const ipHits = new Map();

function checkRateLimit(ip) {
  const now = Math.floor(Date.now() / 1000);
  const windowStart = now - RATE_LIMIT_WINDOW_SECONDS;
  const recent = (ipHits.get(ip) || []).filter((ts) => ts > windowStart);

  if (recent.length >= RATE_LIMIT_MAX_REQUESTS) {
    ipHits.set(ip, recent);
    return false;
  }

  recent.push(now);
  ipHits.set(ip, recent);

  // Prevent unbounded map growth across long-lived isolates.
  if (ipHits.size > 5000) {
    for (const [key, list] of ipHits.entries()) {
      const alive = list.filter((ts) => ts > windowStart);
      if (alive.length === 0) ipHits.delete(key);
      else ipHits.set(key, alive);
    }
  }
  return true;
}

function jsonResponse(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store",
    },
  });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    // Health check
    if (request.method === "GET" && (url.pathname === "/" || url.pathname === "/health")) {
      return jsonResponse({
        ok: true,
        service: "kresmusic-recognize-proxy",
        configured: Boolean(env.AUDD_API_TOKEN),
        rateLimit: `${RATE_LIMIT_MAX_REQUESTS}/${RATE_LIMIT_WINDOW_SECONDS}s`,
      });
    }

    if (request.method !== "POST" || url.pathname !== "/recognize") {
      return jsonResponse({ status: "error", error: { error_message: "Not found" } }, 404);
    }

    if (!env.AUDD_API_TOKEN) {
      return jsonResponse(
        { status: "error", error: { error_message: "Proxy secret AUDD_API_TOKEN is not configured." } },
        503
      );
    }

    const clientIP = request.headers.get("CF-Connecting-IP") || "unknown";
    if (!checkRateLimit(clientIP)) {
      return jsonResponse(
        { status: "error", error: { error_message: "Too many recognition requests. Please wait a minute and try again." } },
        429
      );
    }

    const contentLength = Number(request.headers.get("Content-Length") || "0");
    if (contentLength > MAX_UPLOAD_BYTES) {
      return jsonResponse(
        { status: "error", error: { error_message: "Audio sample too large (max 2 MB)." } },
        413
      );
    }

    let incomingForm;
    try {
      incomingForm = await request.formData();
    } catch {
      return jsonResponse(
        { status: "error", error: { error_message: "Expected multipart/form-data with audio file." } },
        400
      );
    }

    const file = incomingForm.get("file");
    if (!file || typeof file === "string") {
      return jsonResponse(
        { status: "error", error: { error_message: "Missing audio file field." } },
        400
      );
    }

    if (file.size > MAX_UPLOAD_BYTES) {
      return jsonResponse(
        { status: "error", error: { error_message: "Audio sample too large (max 2 MB)." } },
        413
      );
    }

    const upstreamForm = new FormData();
    upstreamForm.set("api_token", env.AUDD_API_TOKEN);
    upstreamForm.set("return", "apple_music");
    upstreamForm.set("file", file, file.name || "sample.m4a");

    try {
      const upstream = await fetch("https://api.audd.io/", {
        method: "POST",
        body: upstreamForm,
      });
      const text = await upstream.text();
      return new Response(text, {
        status: upstream.status,
        headers: {
          "Content-Type": "application/json; charset=utf-8",
          "Cache-Control": "no-store",
        },
      });
    } catch {
      return jsonResponse(
        { status: "error", error: { error_message: "Could not reach recognition upstream service." } },
        502
      );
    }
  },
};
