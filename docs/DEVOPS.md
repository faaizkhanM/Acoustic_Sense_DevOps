# Acoustic Sense: DevOps architecture

This covers the five **MUST ADD** concepts from `Acoustic_Sense_DevOps_Plan.xlsx`, how they fit together, and what is deliberately left out. The progress table is in [DEVOPS_PLAN.md](DEVOPS_PLAN.md).

## How the kit reaches the app

The application lives in [ViRus06-R/Acoustic_sense](https://github.com/ViRus06-R/Acoustic_sense). This repository holds the DevOps layer as `devops-kit/`. The kit has two parts:

- **New files** (infrastructure, CI, tests, `lib/server/env.ts`, `/api/health`) are stored at the path they take in the app.
- **`patches/0001-config-secrets-env-validation.patch`** holds the small edits to existing app files: environment validation and removal of hardcoded credentials.

```bash
git clone https://github.com/ViRus06-R/Acoustic_sense.git app
sh devops-kit/apply-kit.sh app          # copy files + git apply the patch + extend .gitignore
```

The kit is pinned to app commit `a29c0a8`. `apply-kit.sh` is idempotent and falls back to `git apply --3way` if the app has moved on. Once Faaiz has collaborator access, the same result goes into the app repo as one PR (see [Syncing back](#syncing-back-to-the-app-repository)).

## 1. Git workflow

| Piece | File | What it enforces |
|---|---|---|
| Branch naming, commit convention, PR rules, release tags | `devops-kit/CONTRIBUTING.md` | `feat/ fix/ contract/ ci/ test/ docs/ chore/` branches; Conventional Commits with `mqtt/api/...` scopes; `!` + `BREAKING CHANGE:` for payload changes; squash-merge |
| Code owners | `devops-kit/.github/CODEOWNERS` | `@ViRus06-R` owns the app. `@faaizkhanM` owns the DevOps files. **Both** own the contract files (`docs/mqtt-contract.md`, `lib/server/ingest.ts`, `scripts/simulator.py`, `scripts/fleet.json`, `app/api/**`, `lib/server/http.ts`, `lib/server/env.ts`). Authors can't approve their own PRs, so the other person always reviews contract changes. |
| PR template | `devops-kit/.github/pull_request_template.md` | Contract checklist, secrets checklist, CI evidence |
| Contract test | `tests/contract/mqtt-contract.test.ts` | Fails if the documented payload fields, the backend Zod schema and the simulator's payload keys disagree (telemetry, alert, required fields, topics). It turns "keep MQTT in sync" from a promise into a CI gate. |
| Branch protection | `CONTRIBUTING.md` section 5 | Manual one-time GitHub setting: PR + 1 code-owner approval + green Jenkins status |

## 2. Docker and docker-compose

One command starts everything: `docker compose up -d --build --wait`.

```
                      :80/:443 (only public ports)
 Browser ──HTTPS──▶ nginx ──▶ app:3000 (Next.js: web UI + REST API + SSE + MQTT ingestion)
                                 │  ▲
                        SQL      │  │ MQTT (auth + ACL)
                                 ▼  │
                       db:5432 (Postgres 17) ◀── backup (daily pg_dump, 7 days)
                                 ▲              mosquitto:1883 ◀── simulator / ESP32-S3 nodes
                     grafana_ro  │ (read-only)
                    grafana:3000 (127.0.0.1:3001)
```

| Service | Image | Healthcheck | Restart | Persistence |
|---|---|---|---|---|
| `db` | `postgres:17-alpine` | `pg_isready` | unless-stopped | volume `pgdata`; `db/init` creates the read-only `grafana_ro` role |
| `mosquitto` | `eclipse-mosquitto:2` | authenticated `$SYS` subscribe | unless-stopped | volume `mosq_data`. Password file + ACL are generated from env at start; anonymous clients refused |
| `app` | `acoustic-sense/app:<tag>` (built) | `GET /api/health` | unless-stopped | volume `devmail` |
| `nginx` | `nginx:1.27-alpine` | `GET https://127.0.0.1/api/health` | unless-stopped | volume `certs` (self-signed, generated) |
| `grafana` | `grafana/grafana:12.0.0` | `GET /api/health` | unless-stopped | volume `grafana_data`; datasource + dashboard provisioned from git |
| `backup` | `postgres:17-alpine` | (loop) | unless-stopped | bind mount `./backups` (git-ignored) |
| `simulator` (profile `sim`) | `python:3.12-slim` | – | unless-stopped | reads `scripts/` read-only |
| `selenium`, `e2e` (profile `e2e`) | `selenium/standalone-chrome:4.27.0`, `python:3.12-slim` | `/status` ready | – | `./reports` |

`depends_on: condition: service_healthy` orders start-up: db, mosquitto, then app, then nginx. Required secrets use `${VAR:?message}`, so compose refuses to start without them.

**Frontend and backend:** the app is a single Next.js process, so the "backend API" and "web frontend" in the plan are one `app` container. Nginx is the public front.

## 3. CI pipeline (Jenkins)

`devops-kit/Jenkinsfile` is a declarative pipeline. Its Script Path is `Jenkinsfile` in the app repo, or `devops-kit/Jenkinsfile` when the job points at this repo. In that case the Checkout stage clones the app at `APP_REF` and applies the kit.

| # | Stage | Blocking? | What happens |
|---|---|---|---|
| 1 | Checkout | yes | `checkout scm` (+ clone app and `apply-kit.sh` in DevOps-repo mode); image tag = `<sha>-b<build>` |
| 2 | Secret scan | yes | `scripts/ci/check-secrets.sh` |
| 3 | Install + lint | yes | parallel: `npm ci`, ESLint, `next typegen` + `tsc` (node:24); `ruff` on the Python simulator and Selenium tests |
| 4 | Unit tests | yes | Vitest (108 tests) → JUnit `reports/unit.xml` |
| 5 | Security scans | optional, `RUN_SECURITY_SCANS` | `npm audit`, `pip-audit`; only marks the stage UNSTABLE |
| 6 | Build Docker images | yes | throw-away `.env` (`gen-env.mjs --ci`) or a secret-file credential; `docker compose config`; `docker compose build --pull app` |
| 7 | Image scan | optional | Trivy HIGH/CRITICAL; UNSTABLE only |
| 8 | Start stack | yes | `docker compose up -d --wait` (all healthchecks green) |
| 9 | Seed data + simulator | yes | `npm run seed -- --reset`, `configure-stack.mjs` (broker host + Grafana grants), simulator profile, then waits until fresh telemetry rows show up in Postgres |
| 10 | Selenium tests (RBAC) | yes | `docker compose --profile e2e run e2e` → JUnit `reports/selenium.xml` |
| 11 | Push images | when `REGISTRY` is set | `docker login` with the `acoustic-sense-registry` credential; push `<REGISTRY>/app:<tag>` |
| 12 | Approve deploy | when `DEPLOY_HOST` is set, main only | `input` step; only `faaizkhanM` / `ViRus06-R` can approve; 30-minute timeout |
| 13 | Deploy (staged hook) | after approval | `scp` the compose bundle + production `.env` (credential), `docker compose pull && up -d --wait` on the VM |
| 14 | Health + Grafana check | app health blocking, Grafana UNSTABLE-only | `/api/health` through nginx; Grafana `/api/health`, datasource health, dashboard present |
| post | always | – | compose logs to `reports/compose.log`, `down -v`, delete `.env`, archive `reports/**` |

Every build uses its own compose project (`as-ci-<build>`) and non-default host ports, so builds on one agent don't collide.

**Agent prerequisites:** Docker Engine with the compose plugin, and the Jenkins plugins Pipeline, Docker Pipeline, Credentials Binding, JUnit and Timestamps. SSH Agent is needed only for the deploy hook. A GitHub webhook (or the GitHub Branch Source plugin) makes every push trigger the job.

## 4. Automated testing (unit + Selenium)

| Suite | Where | Proves |
|---|---|---|
| Existing 88 Vitest tests | `tests/*.test.ts` | Severity rule, node status, auth flows, lockout, **RBAC guards on the real API handlers**, MQTT ingestion, offline monitor |
| Env validation (9 new) | `tests/env.test.ts` | Production refuses missing/short/placeholder secrets and the dev DB URL; errors never contain secret values |
| MQTT contract (11 new) | `tests/contract/mqtt-contract.test.ts` | Doc ⇄ backend schema ⇄ simulator agree; bad payloads and topics are rejected |
| **Selenium RBAC (7 new)** | `tests/selenium/test_rbac.py` | **Viewer cannot acknowledge** (no button in the UI, and `POST /api/alerts/:id/acknowledge` returns **403** with the alert still Open). **Engineer cannot open Users** (403 page, no Administration menu, `GET/POST /api/users` return **403**). Viewer gets 403 on Users. Positive controls: the Engineer sees Acknowledge on the same alert; the Admin opens Users. |

Each Selenium test signs in through the real login form and checks a rule twice: in the browser, and with `fetch` from the same signed-in session. A hidden button therefore can't pass for real access control. Tests run against Remote Chrome (`SELENIUM_REMOTE_URL`) in CI, or local headless Chrome otherwise.

## 5. Config and secrets management

| Layer | Mechanism |
|---|---|
| Code | No secret has a default in code any more. `DEMO_PASSWORD` (seed, e2e), `MQTT_PASSWORD` / `SIM_MQTT_PASSWORD` (broker sync, simulator) and the verify scripts read env only and exit with a message naming the variable. `DATABASE_URL` goes through `databaseUrl()`, which refuses the dev default in production. |
| Runtime validation | `lib/server/env.ts` (Zod) runs from `instrumentation.ts` at server start. In production it **exits 1** on a missing or short `AUTH_SECRET`, missing `DATABASE_URL`, the dev DB URL, template placeholders, a half-set MQTT pair, or bad URL/port formats. In development it logs the same list. Messages name variables, never values. |
| Templates | `.env.example` (local) and `.env.docker.example` (compose) ship with **empty** secret values. The secret scan fails if a template gets a value. |
| Generation | `node scripts/ci/gen-env.mjs [--ci]` writes `.env` with random URL-safe secrets (mode 600, no `#` or `$`, never printed) and refuses to overwrite without `--force`. |
| Compose | `${VAR:?}` on every secret; Mosquitto builds its password file and ACL from env at start-up; Grafana's DB role can read only the monitoring tables (on `nodes`, specific columns only, so MQTT password hashes stay unreadable). |
| Jenkins | The test stack uses per-build random secrets, so CI stores no DB or auth secret. Long-lived secrets are bound only in their stage: `acoustic-sense-registry` (username/password), `acoustic-sense-deploy-ssh` (SSH key), `acoustic-sense-prod-env` (secret file), and optionally `acoustic-sense-ci-env`. |
| Git | `gitignore-additions.txt` blocks `.env*` (except the two templates), keys and certs, `mosquitto/passwd`, `/backups/`, `*.sql.gz`, `*.dump`, `/.data/`, `/reports/` and caches. `scripts/ci/check-secrets.sh` runs first in the pipeline and fails on tracked env files, keys or dumps, filled templates, the three previously hardcoded passwords, known token formats (private keys, AWS, GitHub, Slack, Google) and literal `password = "..."` assignments. |
| Per-node MQTT credentials | Already handled by the app: generated on register/rotate, shown once, stored only as `$7$` hashes. None are in git. |

**Rotate these:** the old demo-password default and the two broker fallback passwords (backend, simulator) are in the public history of the app repo. Removing them from the code doesn't unpublish them, so don't use them anywhere.

## SHOULD ADD items: staged, not blocking

| Item | State |
|---|---|
| Monitoring (Grafana + `/health`) | `GET /api/health` (200 ok/degraded, 503 when the DB is down) drives the Docker healthchecks. Grafana is provisioned with the "Acoustic Sense - system health" dashboard (nodes online/offline, open alerts, ingestion age, telemetry rate, alerts by severity, per-node heartbeat). The pipeline's Grafana check only marks UNSTABLE. |
| Continuous deployment | Approval-gated `Deploy (staged hook)` stage; runs only when `DEPLOY_HOST` and the credentials exist. |
| Model and config versioning | **Not built.** The model label `AE-MFCC v3 . int8 . 58 KB` is still repeated in `simulator.py`, the seed, `nodes` API and the contract doc. Next step: a versioned `model/manifest.json` (model_int8.tflite SHA-256, MFCC window/hop/n_mfcc, threshold, persistence) shared by firmware and app, checked by the contract test. |
| Security scanning | `RUN_SECURITY_SCANS` parameter: `npm audit`, `pip-audit`, Trivy image scan; non-blocking. |

## Skipped for now

| Concept | Why deferred |
|---|---|
| Kubernetes | One demo server. Compose gives restart policies, healthchecks and volumes; a cluster would add risk without adding anything demonstrable. Each compose service would map to a Deployment + Service if that changes. |
| Terraform / full IaC | Only worth it for an AWS deployment. Until then `docker-compose.yml`, the Jenkinsfile and the provisioning files are the infrastructure as code. |
| ELK / Loki log aggregation | Plain structured container logs (`docker compose logs`, archived by Jenkins) are enough at this scale. |
| Blue-green / canary | No live users and no uptime requirement; a manual approval gate is enough control. |

## Verification record (22 Dec 2026)

Run on Windows 11 against `ViRus06-R/Acoustic_sense@a29c0a8` with the kit applied by `apply-kit.sh`:

| Check | Result |
|---|---|
| `apply-kit.sh` on a pristine CRLF checkout | patch applies cleanly; all 19 modified files and 7 new files identical to the reference implementation |
| `npm run lint` | clean |
| `npx next typegen && npm run typecheck` | clean |
| `npx vitest run` | **108 / 108 passed** (88 existing + 20 new) |
| `ruff check scripts/simulator.py tests/selenium` | clean |
| `sh scripts/ci/check-secrets.sh` | OK on 337 files; probes (tracked dump, old password, private key, literal assignments, path with a space) all detected |
| `docker compose config` without `.env` | refused: names `AUTH_SECRET`, `MQTT_PASSWORD`, ... |
| `gen-env.mjs --ci` + `docker compose --profile sim --profile e2e config` | valid, 9 services |
| `npm run seed` without `DEMO_PASSWORD` | refused (exit 2); with it, it seeds and doesn't print the password |
| Production start with no secrets | exits 1, listing `AUTH_SECRET`, `DATABASE_URL`, `MQTT_PASSWORD` by name only |
| `GET /api/health` | `200 {"status":"ok","db":"up","broker":"connected"}` |
| **Selenium RBAC suite** (local headless Chrome against the kit-applied app on PGlite + Aedes + `next dev`, simulator running) | **7 / 7 passed** |
| Mutation check: Viewer allowed on the acknowledge route | Selenium fails (`assert 200 == 403`), so the suite does catch RBAC regressions; reverted |

**Not run on this machine:** the image build, `docker compose up`, the Grafana container, the containerized Selenium profile, and a Jenkins server run. The C: drive ran out of space (about 20 MB free) during the image pulls, and Docker Desktop's image store then returned I/O errors. To complete the check, free ~10 GB, restart Docker Desktop, and run the [defense demo commands](../README.md#defense-demo-exact-commands). The compose file is validated, the app image recipe is the one built and tested in the earlier audit (`VIVA_DEVOPS_AUDIT.md` section 5), and the only Dockerfile change is the healthcheck URL.

## Syncing back to the app repository

The app repo belongs to `ViRus06-R`. Pushing there needs collaborator (write) access for `faaizkhanM`, or a fork. With access:

```bash
git clone https://github.com/ViRus06-R/Acoustic_sense.git && cd Acoustic_sense
git switch -c ci/devops-must-haves
sh ../Acoustic_Sense_DevOps/devops-kit/apply-kit.sh .
sh scripts/ci/check-secrets.sh . && npm ci && npm run lint && npm test
git add -A && git commit -m "ci: add Jenkins pipeline, compose stack, Selenium RBAC tests and secrets management"
git push -u origin ci/devops-must-haves      # then open the PR; Hamza reviews as code owner
```
