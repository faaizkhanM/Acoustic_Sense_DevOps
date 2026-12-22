# Acoustic Sense: DevOps

This repo holds the DevOps layer for **Acoustic Sense**, an edge-ML acoustic anomaly detection system and final-year project at COMSATS University Islamabad, Wah Campus, by Muhammad Hamza (`ViRus06-R`) and Faaiz Khan (`faaizkhanM`). The application itself is in [ViRus06-R/Acoustic_sense](https://github.com/ViRus06-R/Acoustic_sense).

It implements the five **MUST ADD** items from the project's DevOps plan:

| # | Concept | Where |
|---|---|---|
| 1 | Git workflow: branches, PR review, CODEOWNERS, commit convention, MQTT contract test | [`devops-kit/CONTRIBUTING.md`](devops-kit/CONTRIBUTING.md), [`devops-kit/.github/`](devops-kit/.github) |
| 2 | Docker + docker-compose: Postgres, Mosquitto, app (web + API), Nginx, Grafana, backups | [`devops-kit/docker-compose.yml`](devops-kit/docker-compose.yml) |
| 3 | Jenkins CI pipeline: lint → unit → build → compose up → seed + simulator → Selenium → push → approval → deploy → health | [`devops-kit/Jenkinsfile`](devops-kit/Jenkinsfile) |
| 4 | Automated tests: 108 unit tests + Selenium RBAC suite (Viewer can't acknowledge, Engineer can't open Users) | [`devops-kit/tests/`](devops-kit/tests) |
| 5 | Config and secrets: runtime env validation, empty templates, generated secrets, Jenkins credentials, secret scan | [`devops-kit/lib/server/env.ts`](devops-kit/lib/server/env.ts), [`devops-kit/scripts/ci/`](devops-kit/scripts/ci) |

- **Architecture, pipeline, secrets, skipped items, verification record:** [docs/DEVOPS.md](docs/DEVOPS.md)
- **Status tracker** (the spreadsheet as a table): [docs/DEVOPS_PLAN.md](docs/DEVOPS_PLAN.md)
- **Earlier audit** of the app against the SRDS: [VIVA_DEVOPS_AUDIT.md](VIVA_DEVOPS_AUDIT.md)

## Layout

```
devops-kit/                       applied to the app repo by apply-kit.sh
├── apply-kit.sh                  copy files + apply patches + extend .gitignore
├── patches/0001-config-secrets-env-validation.patch
│                                 edits to existing app files (env validation, no hard-coded secrets)
├── docker-compose.yml  Dockerfile  .dockerignore  .env.docker.example
├── Jenkinsfile                   declarative CI/CD pipeline
├── CONTRIBUTING.md  .github/     Git workflow, CODEOWNERS, PR template, Actions mirror
├── nginx/  mosquitto/  db/init/  grafana/        service config (no secrets)
├── scripts/ci/                   gen-env.mjs · check-secrets.sh · configure-stack.mjs
├── lib/server/env.ts             runtime env validation (Zod)
├── app/api/health/route.ts       GET /api/health
└── tests/                        env + MQTT contract (Vitest) · selenium/ RBAC suite (pytest)
docs/DEVOPS.md  docs/DEVOPS_PLAN.md
```

## Quickstart

You need Git, Docker Desktop (or Engine) with Compose, Node 24 (only for `gen-env.mjs`), and about 10 GB of free disk space. Run these from **Git Bash** (on Windows) or any POSIX shell:

```bash
git clone https://github.com/faaizkhanM/Acoustic_Sense_DevOps.git
git clone https://github.com/ViRus06-R/Acoustic_sense.git app
git -C app checkout a29c0a8                       # the commit the kit is pinned to
sh Acoustic_Sense_DevOps/devops-kit/apply-kit.sh app
cd app

node scripts/ci/gen-env.mjs                        # .env with random secrets (git-ignored, not printed)
docker compose up -d --build --wait                # db, mosquitto, app, nginx, grafana, backup
docker compose exec -T app npm run seed -- --reset
docker compose exec -T app node scripts/ci/configure-stack.mjs
docker compose restart app && docker compose up -d --wait
docker compose --profile sim up -d simulator      # simulated ESP32-S3 nodes over MQTT
```

| What | Where | Login |
|---|---|---|
| Dashboard | <https://localhost> (accept the self-signed certificate) | demo accounts from `DEMO-CREDENTIALS.md`; the password is `DEMO_PASSWORD` in `.env` |
| Grafana | <http://127.0.0.1:3001> → *Acoustic Sense - system health* | `admin` / `GRAFANA_ADMIN_PASSWORD` in `.env` |
| Health | `curl -k https://localhost/api/health` | – |

Stop with `docker compose down` (keeps data), or `docker compose down -v` (wipes the volumes).

## Defense statement

The exact text from `Acoustic_Sense_DevOps_Plan.xlsx` > *Defense Statement*:

> "Every push triggers a Jenkins pipeline that builds Docker images, runs unit tests, starts the full system with docker-compose, runs Selenium tests against it, and deploys. Grafana monitors the running system, and secrets are never stored in the code."

This covers version control, containers, CI/CD, testing, monitoring and security. Say only what has been shown on the demo machine. [docs/DEVOPS_PLAN.md](docs/DEVOPS_PLAN.md#defense-statement-exact-from-the-spreadsheet) lists what makes each clause true. Deployment is a staged, approval-gated hook until a VM is configured.

**In one line per concept:**

- **Git:** feature branches into a protected `main`. Contract files are co-owned, so the other person always reviews them, and a CI contract test fails if the MQTT doc, backend schema and simulator drift apart.
- **Docker:** one `docker compose up` starts 6 services, with healthchecks, `depends_on: service_healthy`, `restart: unless-stopped` and named volumes. Only Nginx is public.
- **Jenkins:** 14 declarative stages. The test stack is throw-away (own project name, random secrets) and is always torn down.
- **Testing:** 108 unit tests (RBAC guards on real handlers, ingestion, MQTT contract, env validation) plus 7 Selenium tests. Each rule is checked in the UI and against the API. A mutation check proved the suite fails if a Viewer is ever allowed to acknowledge.
- **Secrets:** nothing secret in git. The app refuses to start in production with missing or placeholder secrets. CI generates per-build secrets, and long-lived ones are Jenkins credentials bound per stage. `check-secrets.sh` gates the pipeline.

## Defense demo: exact commands

These run from the `app` folder after the Quickstart.

```bash
# 1. Git workflow
git -C ../Acoustic_Sense_DevOps log --oneline --graph -8
cat .github/CODEOWNERS | sed -n '/Shared contracts/,$p'

# 2. Secrets: scan, and the app refusing unsafe config
sh scripts/ci/check-secrets.sh .
git check-ignore -v .env backups/x.sql.gz
docker compose run --rm --no-deps -e AUTH_SECRET=short app   # prints "invalid configuration", exits 1

# 3. Containers
docker compose ps                                 # all (healthy)
curl -k https://localhost/api/health

# 4. Tests
npm ci && npx vitest run                          # 108 passed
docker compose --profile e2e run --rm e2e         # 7 Selenium RBAC tests in Chrome

# 5. Self-healing + monitoring
docker compose exec app node -e "process.kill(1,'SIGTERM')"; sleep 30; docker compose ps app   # restarted, healthy
# open http://127.0.0.1:3001 -> Acoustic Sense - system health
```

For the Jenkins run: create a Pipeline job from SCM with this repo (`devops-kit/Jenkinsfile`) or the app repo (`Jenkinsfile`), then click *Build with Parameters*.

## Status and limits

- **Verified on 22 Dec 2026 on a running stack:**
  - `docker compose up --build --wait` with every service healthy, and `/api/health` returning ok
  - **Selenium RBAC 7/7** in the compose `e2e` profile
  - Grafana datasource and dashboard, and the least-privilege `grafana_ro` role
  - automatic restart of a killed app
  - 108/108 unit tests, lint, typecheck, and the secret scan

  Details are in [docs/DEVOPS.md](docs/DEVOPS.md#full-stack-run-22-dec-2026-after-disk-space-was-freed).
- **App repo:** the kit is merged into `ViRus06-R/Acoustic_sense` `main` as `25e7dbe`. Hamza's post-merge review and branch protection are pending; see [docs/APP_PR_HANDOFF.md](docs/APP_PR_HANDOFF.md).
- **Not yet done:**
  - a Jenkins server run with the GitHub webhook
  - the approval-gated deploy (needs a VM)
  - security scans
  - model/MFCC manifest versioning
  - branch protection on the app's `main`, and Hamza's post-merge review
- Not covered: Mosquitto TLS on 8883, CA-signed certificates, and a separate ingestion-worker container.
