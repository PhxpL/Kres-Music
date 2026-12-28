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
const UPSTREAM_TIMEOUT_MS = 15_000;
const RATE_LIMIT_MAX_REQUESTS = 8;
const RATE_LIMIT_WINDOW_SECONDS = 60;
const VALID_TOKEN_PATTERN = /^[\x21-\x7E]+$/;

async function readBodyWithLimit(request, maxBytes) {
  if (!request.body) return new Uint8Array(0);
  const reader = request.body.getReader();
  const chunks = [];
  let total = 0;

  while (true) {
    const { done, value } = await reader.read();
    if (done) break;
    total += value.byteLength;
    if (total > maxBytes) {
      try { await reader.cancel(); } catch {}
      return null;
    }
    chunks.push(value);
  }

  const combined = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    combined.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return combined;
}

function normalizeToken(raw) {
  const trimmed = typeof raw === "string" ? raw.trim() : "";
  return trimmed;
}

function isTokenFormatValid(token) {
  return token.length > 0 && VALID_TOKEN_PATTERN.test(token);
}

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

    const token = normalizeToken(env.AUDD_API_TOKEN);
    const tokenConfigured = token.length > 0;
    const tokenValidFormat = isTokenFormatValid(token);

    // Health check
    if (request.method === "GET" && (url.pathname === "/" || url.pathname === "/health")) {
      return jsonResponse({
        ok: true,
        service: "kresmusic-recognize-proxy",
        configured: tokenConfigured,
        tokenValidFormat,
        rateLimit: `${RATE_LIMIT_MAX_REQUESTS}/${RATE_LIMIT_WINDOW_SECONDS}s`,
      });
    }

    if (request.method !== "POST" || url.pathname !== "/recognize") {
      return jsonResponse({ status: "error", error: { error_message: "Not found" } }, 404);
    }

    if (!tokenConfigured) {
      return jsonResponse(
        {
          status: "error",
          error: {
            error_code: 900,
            error_message: "Song recognition service is not configured with an AudD API token.",
          },
        },
        503
      );
    }

    if (!tokenValidFormat) {
      return jsonResponse(
        {
          status: "error",
          error: {
            error_code: 900,
            error_message: "Song recognition service has an invalid API token format (contains masked or non-ASCII characters).",
          },
        },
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

    const contentType = request.headers.get("Content-Type") || "";
    if (!contentType.toLowerCase().includes("multipart/form-data")) {
      return jsonResponse(
        { status: "error", error: { error_message: "Expected multipart/form-data with audio file." } },
        400
      );
    }

    const rawBody = await readBodyWithLimit(request, MAX_UPLOAD_BYTES);
    if (rawBody === null) {
      return jsonResponse(
        { status: "error", error: { error_message: "Audio sample too large (max 2 MB)." } },
        413
      );
    }

    let incomingForm;
    try {
      incomingForm = await new Response(rawBody, {
        headers: { "Content-Type": contentType },
      }).formData();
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
    upstreamForm.set("api_token", token);
    upstreamForm.set("return", "apple_music");
    upstreamForm.set("file", file, "sample.m4a");

    try {
      const upstream = await fetch("https://api.audd.io/", {
        method: "POST",
        body: upstreamForm,
        signal: AbortSignal.timeout(UPSTREAM_TIMEOUT_MS),
      });
      const text = await upstream.text();
      let parsed;
      try {
        parsed = JSON.parse(text);
      } catch {
        return jsonResponse(
          { status: "error", error: { error_message: "Recognition upstream returned an invalid response." } },
          502
        );
      }

      if (parsed?.status === "error") {
        const code = Number(parsed?.error?.error_code ?? 0);
        if (code === 900) {
          return jsonResponse(
            {
              status: "error",
              error: {
                error_code: 900,
                error_message: "Song recognition service needs a valid AudD API token.",
              },
            },
            503
          );
        }
        if (code === 901) {
          return jsonResponse(
            {
              status: "error",
              error: {
                error_code: 901,
                error_message: "Recognition limit reached. Try again later or add your own AudD token in Settings.",
              },
            },
            429
          );
        }
        const safeMessage =
          typeof parsed?.error?.error_message === "string" && parsed.error.error_message.trim().length > 0
            ? parsed.error.error_message.trim()
            : "Song recognition failed.";
        return jsonResponse(
          {
            status: "error",
            error: {
              ...(code ? { error_code: code } : {}),
              error_message: safeMessage,
            },
          },
          upstream.status >= 400 ? upstream.status : 502
        );
      }

      return jsonResponse(parsed, upstream.status);
    } catch {
      return jsonResponse(
        { status: "error", error: { error_message: "Could not reach recognition upstream service." } },
        502
      );
    }
  },
};
