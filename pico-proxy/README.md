# pico-proxy

Authenticated reverse proxy for Firefly III API, used by the Pico expense tracker UI.

## Purpose

Pico's browser JS cannot directly call `firefly.sirius.moonblade.work` when off Tailscale. This proxy:
- Lives inside the cluster (firefly namespace)
- Is internet-facing via `picoapi.moonblade.work` but **fully protected by Authentik proxy**
- Holds the Firefly PAT server-side — never exposed to the browser
- Validates `X-Authentik-Username` header (injected by Authentik) as a second check

## Flow

```
Browser → picoapi.moonblade.work
  → Authentik proxy (SSO session required)
  → pico-proxy:8000 (validates X-Authentik-Username)
  → firefly-iii.firefly.svc.cluster.local:80 (Bearer token injected here)
```

## Endpoints

- `GET/POST/PUT/PATCH/DELETE /api/*` — proxied to Firefly with server-side auth
- `GET /healthz` — liveness probe

## Config (env vars)

| Variable | Description |
|----------|-------------|
| `FIREFLY_URL` | Internal Firefly URL, e.g. `http://firefly-iii.firefly.svc.cluster.local:80` |
| `FIREFLY_TOKEN` | Firefly Personal Access Token (from SealedSecret) |
