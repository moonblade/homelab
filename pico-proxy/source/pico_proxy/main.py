"""
pico-proxy: Authenticated reverse proxy for Firefly III API.

Architecture:
  Browser (pico UI) → picoapi.moonblade.work
    → Authentik proxy outpost (SSO auth gate)
    → pico-proxy:8000  ← this service
    → firefly-iii.firefly.svc.cluster.local:80

Security model:
  - Authentik is the outer gate: only authenticated users reach this service.
  - X-Authentik-Username header is injected by Authentik after successful auth.
    If it's missing, we reject (defence in depth — should never happen in normal flow).
  - FIREFLY_TOKEN lives server-side only. Never sent to or stored in the browser.
  - Browser sends no credentials — authentication is session-cookie based via Authentik.
"""

import os
import httpx
from fastapi import FastAPI, Request, Response
from fastapi.responses import JSONResponse
from fastapi.middleware.cors import CORSMiddleware

FIREFLY_URL = os.environ["FIREFLY_URL"]    # e.g. http://firefly-iii.firefly.svc.cluster.local:80
FIREFLY_TOKEN = os.environ["FIREFLY_TOKEN"]

app = FastAPI(title="pico-proxy", docs_url=None, redoc_url=None)

# Allow pico.moonblade.work and pico.sirius.moonblade.work to call this
app.add_middleware(
    CORSMiddleware,
    allow_origins=[
        "https://pico.moonblade.work",
        "https://pico.sirius.moonblade.work",
    ],
    allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
    allow_headers=["Content-Type", "Accept"],
    allow_credentials=True,
)

_client = httpx.AsyncClient(base_url=FIREFLY_URL, timeout=30.0)


@app.api_route("/api/{path:path}", methods=["GET", "POST", "PUT", "PATCH", "DELETE"])
async def proxy(path: str, request: Request):
    # Authentik injects this header after successful auth. Must be present.
    username = request.headers.get("X-Authentik-Username")
    if not username:
        return JSONResponse({"error": "Unauthorized"}, status_code=401)

    body = await request.body()

    forward_headers = {
        "Authorization": f"Bearer {FIREFLY_TOKEN}",
        "Accept": request.headers.get("Accept", "application/vnd.api+json"),
        "Content-Type": request.headers.get("Content-Type", "application/json"),
    }

    try:
        resp = await _client.request(
            method=request.method,
            url=f"/api/{path}",
            headers=forward_headers,
            content=body,
            params=dict(request.query_params),
        )
    except httpx.TimeoutException:
        return JSONResponse({"error": "Firefly upstream timeout"}, status_code=504)
    except Exception as e:
        return JSONResponse({"error": f"Upstream error: {str(e)}"}, status_code=502)

    # Strip hop-by-hop headers before returning
    excluded = {"transfer-encoding", "connection", "keep-alive", "content-encoding"}
    headers = {k: v for k, v in resp.headers.items() if k.lower() not in excluded}

    return Response(
        content=resp.content,
        status_code=resp.status_code,
        headers=headers,
    )


@app.get("/healthz")
async def health():
    return {"ok": True}
