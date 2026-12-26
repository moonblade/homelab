# HOMELAB MONOREPO

Root repository containing all homelab infrastructure and application submodules.

## Memory-First Policy

**Before working on any submodule or component, always search memory first.**

The wiki at `~/basic-memory/` is the authoritative source for how each app works, recent bug fixes, architecture decisions, and anti-patterns. AGENTS.md contains a general overview, but detailed and up-to-date information lives in wiki pages that are added frequently.

```
memory_search("<component name>", mode="semantic")   # e.g. "webtoepub", "abb", "epubaudio", "feeder"
memory_search("<topic>", mode="semantic")             # e.g. "watermark removal", "voice mapping", "flux gitops"
```

Do this **before reading code**, before making changes, and before answering questions about how something works. The wiki may contain:
- Newer architecture or logic not reflected in AGENTS.md
- Known pitfalls and gotchas discovered in previous sessions
- Exact kubectl commands, file paths, thresholds, and config values
- Post-mortems and incident notes explaining why things are the way they are

## OpenWiki — Repo Architecture Search

This repo has an **OpenWiki** at `openwiki/` covering all submodules, infrastructure, and apps. Use it to get an overarching understanding of how systems connect before diving into code.

```python
openwiki_search(root="/Users/moonblade/workspace/homelab", query="<your question>")
# e.g. "how does feeder pipeline work"
# e.g. "NFS mounts for abb"
# e.g. "Authentik SSO proxy auth flow"
# e.g. "Flux image automation"
```

Start here when:
- You're unfamiliar with how a component or subsystem works
- You need to understand cross-service dependencies (e.g. TrueNAS paths, Authentik blueprints)
- You want architecture context before reading source files

Pages are in `openwiki/` and cover: quickstart, k8s-cluster, iac-overview, storage-truenas, authentik-sso, monitoring, abb, webtoepub, epubaudio, expense-tracker, firefly, kestra.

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

**Commands**:
```bash
make kuztomize-flux-sirius  # Bootstrap/update cluster
make create-sealed-secret-key  # Setup kubeseal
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

## Runtime Environment

**This agent runs directly on Luna** (NixOS VM 401, 192.168.1.199). No SSH needed to reach Luna — run commands locally.

| Host | How to reach |
|------|--------------|
| Luna (this machine) | Direct — just run commands |
| Sirius (k8s) | `ssh sirius` or `KUBECONFIG=~/.kube/sirius.yaml kubectl ...` |
| TrueNAS | `ssh truenas` |
| Hades (Proxmox) | Not directly reachable from Luna via SSH — use Proxmox web UI |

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

### New Repository Setup
Whenever a new GitHub repo is created under moonblade/, apply branch protection immediately:
```bash
# Make repo public first (branch protection requires public or GitHub Pro)
gh api repos/moonblade/<repo> -X PATCH -f private=false

# Apply protection: block force pushes and deletions, enforce on admins, no PR review required
gh api repos/moonblade/<repo>/branches/main/protection \
  -X PUT \
  --input - <<'EOF'
{
  "required_status_checks": null,
  "enforce_admins": true,
  "required_pull_request_reviews": null,
  "restrictions": null,
  "allow_force_pushes": false,
  "allow_deletions": false
}
EOF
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

<!-- OPENWIKI:START -->

## OpenWiki

This repository has a generated `openwiki/` evidence index. It is optional just-in-time context, not required startup reading.

- Do not enumerate, preload, or search wikis at task start. Use retrieval when the user asks for it, when unfamiliar architecture or dependency behavior materially affects the task, or when source inspection leaves an important uncertainty. Stop once the question is grounded.
- When those conditions apply and OpenWiki retrieval tools are available, use `openwiki_search` for just-in-time context and `openwiki_read` for the relevant complete sections. If search returns `workspace_required`, ask which listed workspace to use and retry with its ID.
- Use `openwiki_list_workspaces` or `openwiki_list_wikis` when workspace membership itself needs to be discovered.
- If the retrieval tools are unavailable, read `openwiki/quickstart.md` and follow its links to the relevant pages.
- Treat source code and tests as authoritative. A brief's unknowns and review items are verification gaps, not automatic requirements.
- Prefer the narrowest quiet validation that proves the changed behavior. Preserve complete failure output.

Use the repository's documented maintenance process to refresh generated pages after source changes. Check its configuration and completed runs before relying on automatic updates. Do not hand-edit generated OpenWiki pages unless explicitly asked; prefer updating source code/docs and letting OpenWiki regenerate.

<!-- OPENWIKI:END -->
