# HOMELAB MONOREPO

Root repository containing all homelab infrastructure and application submodules.

---

## ⚠️ SECURITY — NON-NEGOTIABLE RULES

**NEVER expose an unauthenticated or weakly-authenticated endpoint to the internet. Ever.**

- Every external URL (`*.moonblade.work` via Cloudflare tunnel) MUST be protected by Authentik proxy or native OIDC.
- `skip_path_regex`, open CORS, or any mechanism that lets unauthenticated requests reach a backend service from the internet is **FORBIDDEN** — even if the backend has its own token auth.
- Do not rationalise "the backend still checks tokens" as sufficient — defence in depth is mandatory. Authentik is the outer wall.
- If a client cannot do browser-based SSO (widget, script, automation), the correct solution is a **backend proxy inside the cluster** that holds credentials server-side, not bypassing Authentik.
- When in doubt: **add auth, not remove it.**

> Violation of these rules must be corrected immediately before any other work continues.

---

## SUBMODULES OVERVIEW

| Submodule | Purpose | Tech Stack |
|-----------|---------|------------|
| `homelab-k8s` | Kubernetes manifests for K3s cluster | Flux GitOps, Kustomize, Helm |
| `homelab-iac` | Infrastructure as Code | Terraform, NixOS, Proxmox |
| `abb` | Audiobook search & download | FastAPI, Alpine.js, TinyDB |
| `webtoepub` | Web novel to EPUB converter | FastAPI, Pandoc, TinyDB |
| `epubaudio` | EPUB to audiobook converter | FastAPI, Kokoro TTS, ONNX |

---

## homelab-k8s

**Purpose**: Kubernetes manifests for K3s cluster "sirius" on NixOS.

**Structure**:
```
homelab-k8s/
├── base/infra/           # Reusable infra bases (Helm/kustomize)
├── clusters/sirius/      # Cluster-specific overlays
│   ├── apps/             # Application manifests (29 apps)
│   ├── bootstrap/        # Flux entry point
│   └── infra/            # Infra overlays
└── secrets/              # git-crypt encrypted
```

**Key Patterns**:
- Flux GitOps with kustomize overlays
- SealedSecrets for secret management
- Base + Overlay pattern for infra
- Image automation with timestamp tags
- Apps enabled/disabled by renaming `bootstrap/apps/<app>.yaml` ↔ `bootstrap/apps/<app>.yaml.disabled`

**Commands**:
```bash
make kuztomize-flux-sirius  # Bootstrap/update cluster
make create-sealed-secret-key  # Setup kubeseal
```

**MANDATORY: When adding or enabling an app** (bootstrap file created or `.disabled` removed):
1. Add entry to **Homer dashboard** (`clusters/sirius/apps/homer-outer/assets/config.yml`) under appropriate service group:
   ```yaml
   - name: "App Name"
     logo: "<icon-url>"
     subtitle: "Short description"
     url: "https://<subdomain>.moonblade.work"
     type: Ping
     method: "HEAD"
     mode: "no-cors"
   ```
2. Add **external + internal monitors** to Uptime Kuma via SQLite (pod in ns `uptime-kuma`):
   - External monitor: URL `https://<name>.moonblade.work`, parent group "External", `accepted_statuscodes_json='["200-302"]'` (Authentik redirects unauthenticated to login)
   - Internal monitor: URL `https://<name>.sirius.moonblade.work`, parent group "Internal"
   - See wiki [[uptime-kuma]] for exact INSERT SQL and pitfalls

**MANDATORY: When disabling or removing an app** (bootstrap file renamed to `.yaml.disabled` or deleted):
1. Remove its entry from **Homer dashboard** (`clusters/sirius/apps/homer-outer/assets/config.yml`).
2. Set its **Uptime Kuma monitors** to `active=0` — do NOT delete (preserves history):
   ```bash
   kubectl -n uptime-kuma exec <pod> -- sqlite3 /app/data/kuma.db \
     "UPDATE monitor SET active=0 WHERE name IN ('<App Name>', '<App Name> Internal');"
   ```

---

## homelab-iac

**Purpose**: Infrastructure as Code for Proxmox VMs, NixOS, and TrueNAS.

**Structure**:
```
homelab-iac/
├── athena/               # First Proxmox server (hosts Luna)
├── hades/                # Second Proxmox server (hosts Sirius, TrueNAS)
│   ├── sirius/           # k3s cluster VM (VMID 301)
│   ├── luna/             # Desktop VM with Sunshine (VMID 401)
│   └── truenas/          # TrueNAS SCALE config
├── secrets/              # git-crypt encrypted
└── terraform-modules/    # Reusable Terraform modules
```

**VM Inventory**:
| VM | Host | IP | Purpose |
|----|------|-----|---------|
| Sirius | Hades | 192.168.1.150 | k3s cluster |
| Luna | Athena | 192.168.1.199 | NixOS desktop + Sunshine |
| TrueNAS | Hades | 192.168.1.10 | Storage |

**Commands**:
```bash
cd hades/sirius && make deploy   # Deploy k3s changes
cd hades/luna && make deploy     # Deploy desktop changes
cd hades/truenas && make apply   # Apply TrueNAS config
```

---

## abb (Audiobookbay Downloader)

**Purpose**: Web app for searching AudiobookBay via Jackett and managing torrent downloads.

**Structure**:
```
abb/
├── source/abb/
│   ├── main.py           # FastAPI app, routes, auth
│   ├── torrent.py        # Torrent clients (Transmission, qBittorrent, Decypharr)
│   ├── audiobookbay.py   # Jackett search integration
│   ├── beetsapi.py       # Beets library auto-import
│   └── models.py         # Pydantic models
├── static/               # Alpine.js + Tailwind UI
└── secrets/              # git-crypt encrypted env files
```

**Features**:
- Multi-client support: Transmission, qBittorrent, Decypharr
- Authentik SSO integration
- Goodreads "to-read" shelf sync
- Beets auto-import for library organization

**Commands**:
```bash
make venv && make requirements  # Setup
make run                        # Dev server (port 9000)
make build                      # Docker image
```

**Anti-patterns**:
- Never add local/database auth (removed intentionally)
- Never hardcode API keys (use constants.py)
- Never use `scripts/legacy/abb.py` (legacy CLI)

---

## webtoepub

**Purpose**: Automated web novel to EPUB converter with Kindle delivery.

**Structure**:
```
webtoepub/
├── main.py           # FastAPI server, periodic task runner
├── feeder.py         # Core: download → clean → convert → email
├── db.py             # TinyDB operations
├── mail.py           # Gmail SMTP sender
├── models.py         # Pydantic models (Entry, Feed, EntryType)
├── templates/        # Jinja2 (dark-themed UI)
└── secrets/          # git-crypt encrypted (mailconfig.json)
```

**Supported Sites**:
- Royal Road (with TOC scraping for compiled books)
- The Wandering Inn
- Any RSS feed (generic support)

**Data Flow**:
```
execute() → get_feed_list() → process_feed() → process_feed_item()
    ↓
download() → clean() → convert_to_epub() → prepare_email()
    ↓
send_batch_emails() → add_entry() to TinyDB
```

**Commands**:
```bash
make venv && make requirements  # Setup
make run                        # FastAPI server (port 9000)
make feeder                     # Run feed processor once
```

**Anti-patterns**:
- Never exceed `MAX_BATCH_SIZE` (batch fails entirely)
- Never modify `webtoepub.py` (legacy, uses pickle DB)
- Never commit `secrets/mailconfig.json`

---

## epubaudio (EPUB to Audiobook)

**Purpose**: AI-powered EPUB to audiobook converter with multi-voice narration.

**Structure**:
```
epubaudio/
├── main.py               # FastAPI application & endpoints
├── converter.py          # EPUB parsing + TTS conversion
├── preprocessor.py       # Expressive preprocessing (dialogue, thoughts)
├── voice_mapping_store.py # Persistent character-voice mappings
├── job_manager.py        # Job state persistence
├── models/               # TTS model files (Kokoro ONNX)
├── static/               # CSS, voice samples
└── voice_mappings/       # Character voice assignments per book
```

**Features**:
- 27 English voices (US/UK, male/female)
- Automatic speaker detection for dialogue
- Different voices for different characters
- ACX/Audible-compliant pause timing
- Stop/resume conversions

**Prosody Control**:
| Content | Speed | Pause After |
|---------|-------|-------------|
| Narration | 1.0x | 0.7s |
| Dialogue | 1.05x | 0.4s |
| Thoughts | 0.92x | 0.5s |
| Chapter start | 0.95x | 3.5s |

**Commands**:
```bash
make setup    # Create venv, install deps, download models
make run      # Start server (port 3002)
make logs     # Tail logs
```

**API Endpoints**:
| Method | Endpoint | Description |
|--------|----------|-------------|
| POST | `/upload` | Upload EPUB, start conversion |
| GET | `/jobs/{id}` | Get job status/progress |
| POST | `/jobs/{id}/stop` | Pause conversion |
| GET | `/jobs/{id}/audio/{chapter}` | Download MP3 |

---

## COMMON PATTERNS

### Git Workflow (all submodules)
- All changes via PR (never push directly to main)
- Log changes in README or CHANGELOG
- Wait for human approval before merging
- After merging changes in a submodule, always update the parent homelab repo:
  ```bash
  git add <submodule> && git commit -m "update <submodule> submodule: <brief description>" && git push
  ```

### Secrets Management
- All secrets in `secrets/` directories
- git-crypt encrypted
- Never commit unencrypted credentials

### Docker
- All apps have Dockerfile
- Most have docker-compose examples
- Image automation via Flux (homelab-k8s)

## DOMAIN MAPPING

| External Domain | Internal Domain | App |
|-----------------|-----------------|-----|
| homer.moonblade.work | homer.sirius.moonblade.work | Homer dashboard |
| abb.moonblade.work | abb.sirius.moonblade.work | Audiobookbay Downloader |
| feeder.moonblade.work | feeder.sirius.moonblade.work | Web to EPUB |
| audiobook.moonblade.work | audiobook.sirius.moonblade.work | Audiobookshelf |
| firefly.moonblade.work | firefly.sirius.moonblade.work | Firefly III (Finance) |
| grafana.moonblade.work | grafana.sirius.moonblade.work | Grafana (Monitoring) |
| status.moonblade.work | - | Uptime Kuma |
| ollama.moonblade.work | 192.168.1.199:11434 | Ollama LLM (Luna, NVIDIA GPU, qwen3:14b) |
