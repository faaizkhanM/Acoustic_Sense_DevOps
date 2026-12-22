# Acoustic Sense: DevOps audit for the viva

> **Update 22 Dec 2026:** this audit predates branch `feat/devops-must-haves`. Jenkins (`devops-kit/Jenkinsfile`), Selenium RBAC tests, Grafana, Mosquitto authentication and runtime secret validation now exist in the kit. Rows below that say "No" for those reflect the app repo as audited. Current state: [docs/DEVOPS.md](docs/DEVOPS.md).

Audited 18 Dec 2026 against `https://github.com/ViRus06-R/Acoustic_sense.git` @ `a29c0a8` (branch `main`) and `Acoustic_Sense_SRDS.docx` (Figure 5.1 extracted from the document). Every path, line number and SHA below was read from the cloned repository or from the GitHub API, not assumed.

## 1. Verdict in one paragraph

The committed repository is a well-tested **Next.js 16 monolith** (web UI + REST API + MQTT ingestion worker in one process) with real security hardening and 88 passing tests. It contains **no Dockerfile, no docker-compose file, no Nginx config, and no `.github/workflows`**. The repo's own `VERIFICATION_REPORT.md:48` and `:78` say so. Its only documented deployment is **Vercel + Neon** (`docs/deploy-vercel.md`), which the SRDS never mentions. The SRDS (OE-5, AVL-1, MNT-3, POR-2, Figure 5.1) promises Docker containers, restart policies, daily backups, a single `docker compose` command and Nginx. Those exist only in the SRDS today. A tested remediation kit is in `devops-kit/` next to this file; it is **not in the repo until you commit it**.

## 2. What was inspected

```
git clone https://github.com/ViRus06-R/Acoustic_sense.git
git remote -v ; git branch -a ; git tag -l ; git log --all --format='%h %ad %an | %s' --date=short
git ls-files | grep -iE 'docker|compose|nginx|\.github|jenkins|terraform|ansible|prometheus|grafana|k8s|helm|\.ya?ml$'
git grep -n -iE 'docker|nginx|compose|kubernetes|terraform|ansible|jenkins|prometheus|grafana|selenium'
GitHub API: /pulls?state=all, /issues?state=all, /releases, /tags, /branches, /actions/workflows
```

Git facts:

- 2 commits, both on 2026-12-01, both by `Muhammad-Hamza-Ranjha`:
  - `60bcb30`: the whole application.
  - `a29c0a8`: "Vercel deployment: SMTP email, serverless-safe background jobs, deploy guide".
- 1 branch (`main`, not protected), 0 tags, 0 PRs, 0 issues, 0 releases, 0 workflows.
- Repo created 2026-11-24, public.
- **Faaiz has no commits.**

## 3. Verification table

| Concept | Status | Exact location | Key proof | Viva talking point |
|---|---|---|---|---|
| Git: history | **Verified (thin)** | `git log` | 2 commits (`60bcb30`, `a29c0a8`), one author | Be honest: the code was developed locally and pushed as a snapshot. Show the follow-up DevOps work as a proper branch + PR (section 6). |
| Git: branching | **Missing** | `git branch -a` | only `main`; no protection | Planned: feature branches + PR review + protected `main`. |
| Git: `.gitignore` | **Verified** | `.gitignore:33-34` (`.env*`), `:36-37` (`.vercel`), `:43-49` (`/.data/`, `/dev-mail/`, `/mosquitto/passwd`, `/mosquitto/acl`, `!.env.example`, `/.qa/`) | Secrets, DB files and broker credentials never committed | "Secrets live in `.env.local`, which is git-ignored; only `.env.example` with empty secrets is tracked." |
| Git: shared MFCC config / model manifest sync (SRDS CON-4, FR11.5) | **Planned in SRDS only** | No `manifest.json`, no MFCC config, no `training_pipeline.py`, no firmware in repo. The model label is hard-coded in `app/api/nodes/route.ts:59`, `scripts/seed.ts:125`, `scripts/simulator.py:176`, `docs/mqtt-contract.md:36` | `README.md:174` warns to keep "AE-MFCC v3 . int8 . 58 KB" in sync by hand | "This repo is the dashboard only. Firmware and TinyML pipeline are separate; the manifest-driven sync is future work." Do not claim it exists. |
| GitHub: remote | **Verified** | `git remote -v` | `origin https://github.com/ViRus06-R/Acoustic_sense.git` | Also referenced in `docs/deploy-vercel.md:40`. |
| GitHub: PRs / issues / releases | **Missing** | GitHub API | all empty | Fixable tonight: one PR + one tag `v0.2.0` (section 6). |
| GitHub Actions | **Missing** | `/actions/workflows` → `total_count: 0` | — | Kit adds `.github/workflows/ci.yml` (lint, typecheck, test, docker build). |
| Dockerfile | **Missing in repo** (SRDS OE-5, POR-2) | `VERIFICATION_REPORT.md:48` "there is no docker-compose or Dockerfile in the repo" | `README.md:23` "No Docker ... needed for the demo" | Kit `Dockerfile`: Node 24 (repo needs `>=24.7`, `package.json:5-7`), non-root user, HEALTHCHECK. |
| Docker Compose | **Missing in repo** (SRDS MNT-3) | `VERIFICATION_REPORT.md:78`, `:357` | — | Kit `docker-compose.yml`: db, mosquitto, app, nginx, backup. |
| Healthchecks / restart policies | **Missing in repo** (SRDS AVL-1) | — | — | Kit: `restart: unless-stopped` on all 5 services, healthchecks on db/mosquitto/app, `depends_on: condition: service_healthy`. |
| Image tags | **Missing** | — | — | Kit: `acoustic-sense/app:${APP_TAG:-local}`; CI builds `:${{ github.sha }}`. |
| Volumes / persistence | **Partial (non-Docker)** | `scripts/db-server.ts:5,12` persists PGlite to `./.data/pg` (git-ignored `.gitignore:44`) | Local file persistence, not a Docker volume | Kit: named volumes `pgdata`, `mosq_data`, `certs`, `devmail`; bind mounts for `mosquitto.conf`, `nginx.conf`, `./backups`. |
| DB backups (SRDS AVL-1 "daily, restore tested") | **Missing in repo** | — | — | Kit `backup` service: daily `pg_dump`, 7-day retention. Restore tested (section 5). |
| Nginx / reverse proxy | **Missing in repo** (Fig 5.1 "served by Nginx") | Only advice: `README.md:134`, `.env.example:13-15`, `lib/server/auth.ts:58-68`, `VERIFICATION_REPORT.md:354` | The app expects a proxy that **overwrites** `X-Forwarded-For` | Kit `nginx/nginx.conf`: 80→443 redirect, TLS 1.2/1.3, XFF overwrite, SSE tuning. |
| TLS termination | **App-side only** | `next.config.ts:30` HSTS, `:19` `upgrade-insecure-requests`; `lib/server/auth.ts:70` cookies `secure` in production | HTTPS is *required* in production (secure cookies) but nothing in the repo terminates it, except Vercel | Kit: Nginx terminates TLS (self-signed for demo). |
| `/api/v1` proxy | **Mismatch** | Routes are `app/api/**/route.ts` → `/api/...`; `proxy.ts:70-72` matcher `/api/:path*` | No versioned prefix anywhere | "Our API is `/api/*`; versioning is future work." Don't say `/api/v1`. |
| Socket.IO WebSocket upgrade | **Mismatch: SSE, not Socket.IO** | `app/api/stream/route.ts:7-11`; `README.md:16` | Server-Sent Events over plain HTTP; no WebSocket in the codebase | SRDS tools table (line "Node.js (Express), Socket.IO") and Fig 5.1 "REST + WebSocket" are outdated. Nginx needs `proxy_buffering off` (SSE), not `Upgrade` headers. |
| Internal vs exposed ports | **Missing in repo** | Local: db 5432, broker 1883, web 3000 all on host (`README.md:38-49`) | — | Kit: only 80/443 public; 3000 and 5432 internal; 1883 on `127.0.0.1` only. |
| MQTT broker TLS 8883 (SRDS CI-1) | **Documented, not automated** | `docs/broker.md:22-42` (mosquitto.conf with `listener 8883`, ACL, password file), `:44-50` openssl | Dev uses the Aedes broker (`scripts/broker.ts`) | Kit runs Mosquitto 2 on 1883 for the demo; 8883 is the next step using `docs/broker.md`. |
| Security headers / CORS / CSRF | **Verified** | `next.config.ts:8-31`, `proxy.ts:14-67`, `lib/server/http.ts:30-52` | CSP, HSTS, X-Frame-Options; origin allow-list; `x-requested-with: acoustic-sense` + Origin/Host check | Good DevSecOps talking point. |
| Actual hosted deployment | **Verified (doc only)** | `docs/deploy-vercel.md:1-73`; `lib/server/background.ts:7` disables MQTT on Vercel | Vercel + Neon Postgres; **MQTT ingestion off on Vercel** (`deploy-vercel.md:10,73`) | "Vercel hosts the UI/API; live ingestion needs a long-running host, which is why Docker on a Linux VM is the SRDS target." |
| Automated testing | **Verified** | `package.json:14,22-24`; `tests/*.test.ts` (Vitest, 88 tests); `playwright.config.ts:10-33` + 6 specs in `tests/e2e/` | Re-run inside the Docker image: 88/88 passed | Playwright fills the role Selenium would. |

### Adjacent / studied concepts

| Tool | In repo? | In SRDS? | Honest statement |
|---|---|---|---|
| AWS EC2 / S3 | No | No (the 19 "S3" hits are "ESP32-**S3**") | "The compose stack would run unchanged on an Ubuntu EC2 instance; `./backups` could be pushed to S3 with `aws s3 sync`." |
| GitHub Actions | No (0 workflows) | No | Kit adds `ci.yml`. |
| Jenkins | No | No | Studied; Actions chosen because the code is on GitHub. |
| Prometheus / Grafana | No | No | Studied; next step would be scraping postgres/nginx exporters. |
| Kubernetes | No | No | Studied; each compose service maps to a Deployment + Service, `pgdata` to a PVC. |
| Terraform | No | No | Studied; would provision the EC2 instance + security group (80/443/8883). |
| Ansible | No | No | Studied; would install Docker and run `docker compose up -d`. |
| Selenium | No | No | Playwright is used instead (`playwright.config.ts`). |
| Vercel | **Yes** (`docs/deploy-vercel.md`) | No | Real, documented deployment path. |

**Rule for the viva:** say "studied" or "planned" for every row marked No. Never say "we used".

## 4. SRDS Figure 5.1 vs the repository

| Figure 5.1 element | Repository reality | Gap |
|---|---|---|
| Application Server: **Docker / Node.js 20** | Node `>=24.7` (`package.json:5-7`); no Docker | Kit Dockerfile uses `node:24`. Update SRDS OE-5 to Node 24. |
| `backend-api`: **REST + WebSocket, JWT** | Next.js Route Handlers, **SSE**, HMAC-signed 15-min access token + rotating refresh token in HttpOnly cookies (`README.md:131`) | Update SRDS tools table and Fig 5.1 label to "REST + SSE". |
| `ingestion-worker`: MQTT subscriber, monitor | **In the same Next.js process** (`instrumentation.ts:1-6` → `lib/server/background.ts`) | Not a separate container. Say so; splitting it out is future work. |
| `web-dashboard (React build)` **served by Nginx** | Next.js server renders the UI; no Nginx | Kit: Nginx reverse-proxies to Next.js (it does not serve static files). |
| Broker Host: **Docker**, Mosquitto 2.x, ACL, TLS | Aedes dev broker; Mosquitto documented in `docs/broker.md` | Kit: `eclipse-mosquitto:2` container (no ACL/TLS yet). |
| MQTT :1883 **internal**, :8883 **TLS** to nodes | 1883 only | 8883 listener not in kit; follow `docs/broker.md:33-41`. |
| HTTPS/WSS :443 | None in repo | Kit: Nginx 443 with TLS 1.2/1.3. |
| PostgreSQL **15**, TCP :5432 | PGlite (Postgres 17 WASM) locally; Neon on Vercel | Kit: `postgres:17-alpine`, 5432 internal only. |
| FCM / APNs push | **Not implemented**: in-app toasts only (`README.md:177`) | Say "planned". |
| Flutter app, firmware, `training_pipeline.py`, `model.tflite + manifest.json` | **Not in this repo** | Say they live elsewhere / are in progress. Do not show this repo as proof of them. |

## 5. Remediation kit (tested)

Folder: `devops-kit/` (copy its contents into the repo root).

| File | Purpose |
|---|---|
| `Dockerfile` | 2-stage build on `node:24-bookworm-slim`, runs as `node`, HEALTHCHECK on `/api/public/branding` |
| `.dockerignore` | Keeps `node_modules`, `.next`, `.git`, `.data`, `.env*`, video and screenshots out of the build context |
| `docker-compose.yml` | `db` (postgres:17) · `mosquitto` (eclipse-mosquitto:2) · `app` · `nginx` (1.27) · `backup` (daily pg_dump) |
| `nginx/nginx.conf` | 80→443, TLS, XFF overwrite, SSE location for `/api/stream`, 2 MB body limit |
| `nginx/gen-cert.sh` | Creates a self-signed cert on first start (runs from `/docker-entrypoint.d/`) |
| `mosquitto/mosquitto.conf` | Persistence on, listener 1883 (demo) |
| `.env.docker.example` | `POSTGRES_PASSWORD`, `AUTH_SECRET`, `APP_URL`, `APP_TAG` |
| `.github/workflows/ci.yml` | lint → typecheck → test → docker build → `docker compose config` |
| `gitignore-additions.txt` | Append to `.gitignore`: `/backups/` and `!.env.docker.example` (the existing `.env*` rule would otherwise hide the example file) |

**What I actually ran (Docker 29.8 / Compose 5.5 on this PC, against a clone of `a29c0a8`):**

| Test | Result |
|---|---|
| `docker compose config` | valid |
| `docker compose build` | `next build` succeeds inside the image |
| `docker compose up -d` | all 5 services up; db, mosquitto and app report **healthy** |
| `http://localhost/login` | `301` → `https://localhost/login` |
| `https://localhost/login` | `200`; `Server: nginx`, HSTS and CSP headers present |
| `http://localhost:3000` from host | refused (app is internal only) |
| Login as Admin via HTTPS + `/api/dashboard` | `200` / `200` |
| `/api/stream` through Nginx | SSE `event: hello` with `"broker":"connected"` |
| Forged `X-Forwarded-For: 6.6.6.6` | ignored; audit log shows the real peer IP |
| Simulator → Mosquitto → app → Postgres | `[mqtt] connected to mosquitto:1883`; fresh `last_heartbeat_at`; 142 telemetry rows in 5 min |
| Crash `app` (SIGTERM to PID 1) | auto-restarted (`RestartCount=1`), healthy again |
| `docker compose down` then `up` | 4 named volumes kept; 5 users and 207k telemetry rows still there |
| Backup service | `backups/acoustic_sense_<date>.sql.gz` written (2.8 MB) |
| Restore backup into a scratch DB | 5 users, 24 machines restored |
| CI steps inside the image | lint clean, typecheck clean, **88/88 tests pass** |

**One manual step:** the broker host is stored in the database (default `127.0.0.1`, `lib/shared/settings-schema.ts:137-139`). After seeding, set it to `mosquitto`, either:

- in the UI: **Settings > MQTT and broker > Host = `mosquitto`** > Save (`docs/broker.md:63` says it reconnects without restart; I did not test the UI route), or
- by SQL (tested), from Git Bash:

  ```
  docker compose exec db psql -U postgres -d acoustic_sense -c "INSERT INTO settings(key,value) VALUES ('broker','{\"host\":\"mosquitto\"}') ON CONFLICT (key) DO UPDATE SET value = settings.value || EXCLUDED.value;"
  docker compose restart app
  ```

**Not covered by the kit:** Mosquitto ACL + TLS on 8883, real (non-self-signed) certificates, a separate ingestion-worker container, FCM push, and the firmware/ML pipeline.

## 6. Tonight: put it in the repo (PowerShell)

Faaiz needs collaborator (write) access on `ViRus06-R/Acoustic_sense`. Committing from Faaiz's own account also fixes the "one author" problem honestly, because the DevOps work really is his.

```powershell
git clone https://github.com/ViRus06-R/Acoustic_sense.git; cd Acoustic_sense
git switch -c devops/docker-compose
robocopy "C:\Users\Faaiz Khan\Documents\Acoustic Sense Devops\devops-kit" . /E
Get-Content gitignore-additions.txt | Add-Content .gitignore; Remove-Item gitignore-additions.txt
git add Dockerfile .dockerignore docker-compose.yml nginx mosquitto/mosquitto.conf .env.docker.example .github .gitignore
git status            # confirm: no .env, no backups/
git commit -m "Add Docker Compose stack (Postgres, Mosquitto, app, Nginx TLS, daily backups) and CI workflow"
git push -u origin devops/docker-compose
gh pr create --fill   # or open the PR on github.com; let CI run, then merge
git switch main; git pull
git tag -a v0.2.0 -m "Containerised deployment per SRDS MNT-3 / AVL-1"; git push origin v0.2.0
```

Then bring the stack up and leave it running for the viva:

```powershell
Copy-Item .env.docker.example .env
node -e "console.log(require('crypto').randomBytes(48).toString('base64url'))"   # paste into AUTH_SECRET in .env
docker compose up -d --build
docker compose exec app npm run seed -- --reset
# set broker host to "mosquitto" (section 5), then:
python -m pip install paho-mqtt
python scripts/simulator.py          # reaches the container broker on 127.0.0.1:1883
```

Open `https://localhost` and accept the self-signed certificate warning once (Advanced > Proceed).

## 7. Three-minute lecturer demo

Use `curl.exe`, not `curl`: in Windows PowerShell 5.1, `curl` is an alias for `Invoke-WebRequest`.

| Time | Command / action | What to say |
|---|---|---|
| **0:00** Git | `git remote -v` · `git log --oneline --graph --all` · `git branch -a` · `git tag` | "Origin is GitHub. The app was pushed as one snapshot, and the DevOps layer went through a feature branch, a PR with CI, and a tagged release `v0.2.0`." |
| **0:25** GitHub | Browser: the merged PR and the green Actions run | "CI runs lint, typecheck, 88 tests and a Docker build on every push and PR." |
| **0:45** Compose | `docker compose ps` · open `docker-compose.yml` | "Five services, one command (SRDS MNT-3). `restart: unless-stopped` everywhere, healthchecks, and `depends_on: service_healthy`, so the app waits for Postgres and the broker." |
| **1:15** Nginx | `curl.exe -sI http://localhost/login` (301) · `curl.exe -skI https://localhost/login` (HSTS, `Server: nginx`) · `curl.exe -s -m 3 http://localhost:3000` (fails) | "Nginx terminates TLS and is the only public entry; 3000 and 5432 stay on the internal network. It overwrites X-Forwarded-For so rate limits can't be spoofed, and turns buffering off for our SSE stream." |
| **1:50** Resilience | `docker compose exec app node -e "process.kill(1,'SIGTERM')"` · wait 15 s · `docker inspect -f '{{.RestartCount}}' acoustic-sense-app-1` (1) | "Kill the backend and Docker restarts it (SRDS AVL-1)." |
| **2:15** Persistence | `docker volume ls` · `dir backups` | "Named volumes survive `docker compose down`; a daily `pg_dump` lands in `./backups`. We tested a restore." |
| **2:35** Live | Browser: dashboard with the simulator running | "Simulator → Mosquitto container → ingestion → Postgres → SSE through Nginx, all in containers." |
| **2:50** Close | — | "Not yet done: Mosquitto TLS on 8883, FCM push, and the ML manifest sync. Those are on the roadmap, and we haven't claimed them." |

**Fallback if you do not commit the kit:** show `VERIFICATION_REPORT.md:78` and `docs/deploy-vercel.md`. Say that the repo deploys to Vercel today, and that the SRDS Docker target is prepared but not yet merged. Show the kit from this folder, running.

## 8. Likely questions

- **"Where is Docker in your repo?"** Before the PR it wasn't there (`VERIFICATION_REPORT.md:48`). Now: `docker-compose.yml`, merged through the PR (show it).
- **"Why SSE, not WebSockets/Socket.IO as in your SRDS?"** Updates only flow server → browser, SSE works over plain HTTPS and through proxies, and it reconnects on its own. The SRDS tools table needs updating.
- **"Why Node 24 when the SRDS says 20?"** Password hashing uses Node's built-in argon2id, which needs Node ≥ 24.7.
- **"Why is the ingestion worker not separate?"** It runs in the Next.js process via `instrumentation.ts`. On Vercel it is switched off (`background.ts:7`), which is exactly why a long-running container host is needed.
- **"How are secrets handled?"** `.env*` is git-ignored (`.gitignore:34`). Compose fails fast if `AUTH_SECRET` or `POSTGRES_PASSWORD` is missing (`${VAR:?}`).
- **"Only one person committed?"** Answer truthfully about who wrote what. The DevOps PR is Faaiz's.
