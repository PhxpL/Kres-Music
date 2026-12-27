# KresMusic Song Recognition Proxy (Cloudflare Worker)

A zero-cost Cloudflare Worker proxy that keeps your `AUDD_API_TOKEN` private on the server side so every KresMusic user can recognize songs without entering an API key (even on ad-hoc signed macOS builds where Apple ShazamKit returns error 202).

## Features
- **Secret isolation**: `AUDD_API_TOKEN` lives strictly inside Cloudflare Worker Secrets (`env.AUDD_API_TOKEN`).
- **Rate limiting**: Caps requests at `8 / 60s` per IP to protect your free quota.
- **Upload cap**: Rejects files larger than `2 MB`.
- **Health check**: `GET /` returns `{ ok: true, configured: true/false }`.

## Deploy in 3 Steps
```bash
cd workers/recognize-proxy
npx wrangler login
npx wrangler secret put AUDD_API_TOKEN   # paste token from https://dashboard.audd.io/
npx wrangler deploy
```

Copy the deployed `https://kresmusic-recognize-proxy.<subdomain>.workers.dev` URL and set it as `defaultProxyURL` in `Sources/RushCore/Sound/SongRecognizer.swift` (or in `UserDefaults` key `rush.recognize.proxyURL`).
