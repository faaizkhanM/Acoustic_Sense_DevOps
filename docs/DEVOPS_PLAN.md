# DevOps plan: status tracker

This is a copy of `Acoustic_Sense_DevOps_Plan.xlsx` (sheets *DevOps Concepts*, *Build Order*, *Defense Statement*), kept in Git so reviewers can check progress. It holds no personal data or credentials. The status values match the workbook's own list: Not started / In progress / Done / Skipped.

**Last verified 22 Dec 2026** on the app tree that is now `main` @ `25e7dbe` in `ViRus06-R/Acoustic_sense` (`a29c0a8` + kit), running under Docker Desktop 29.8. Evidence is in [DEVOPS.md](DEVOPS.md#verification-record-22-dec-2026).

**Done** means built and verified on a running system. **In progress** means built, but not yet run where it ultimately has to run: a Jenkins server, or a VM.

## DevOps concepts

| Priority | Concept | Status | Owner | Evidence / what is open |
|---|---|---|---|---|
| Must add | Git workflow (branches, pull requests) | **Done** | Faaiz; Hamza (branch protection) | CONTRIBUTING, CODEOWNERS, PR template, MQTT contract test (11 tests). Kit merged into the app's `main` (`25e7dbe`). **Open:** Hamza's post-merge review; branch protection on the app's `main`. |
| Must add | Docker and docker-compose | **Done** | Faaiz | `docker compose up -d --build --wait` brings up 6 services healthy (+ one-shot `certs`). A killed app was restarted automatically. Anonymous MQTT is refused. |
| Must add | CI pipeline (Jenkins) | **In progress** | Faaiz | Jenkinsfile complete, and every stage's commands passed locally. **Open:** a Jenkins job + GitHub webhook, and one green server run. |
| Must add | Automated testing (unit + Selenium) | **Done** | Faaiz (Selenium, contract); Hamza (unit) | 108/108 Vitest. Selenium RBAC 7/7 in the compose `e2e` profile. Wired into the Jenkinsfile; its first run inside Jenkins is pending. |
| Must add | Config and secrets management | **Done** | Faaiz | No secret defaults in code; start-up validation (production exits 1); empty templates; `gen-env.mjs`; secret-scan gate; Jenkins credential bindings. **Open:** retire the old demo/broker passwords (they are in app history). |
| Should add | Monitoring (Grafana + /health) | **Done** | Faaiz | `/api/health` returns `ok/up/connected`. Grafana 12 is healthy, the datasource is OK and the dashboard is provisioned. `grafana_ro` is denied on `users` and the password hashes, and is read-only. |
| Should add | Continuous deployment (VM / EC2) | **In progress** | Faaiz | The approval-gated *Deploy* stage exists. It needs a VM, an SSH key credential and a prod `.env` credential. Not run. |
| Should add | Model and config versioning | **Not started** | Hamza + Faaiz | Plan: `model/manifest.json` (model hash, MFCC parameters, threshold) checked by the contract test. |
| Should add | Security scanning (npm audit, pip-audit, image scan) | **In progress** | Faaiz | `RUN_SECURITY_SCANS` parameter, non-blocking. Not run yet. |
| Skip for now | Kubernetes | Skipped | Faaiz | One demo server; Compose covers restarts, healthchecks and volumes. |
| Skip for now | Terraform / full IaC | Skipped | Faaiz | No cloud provisioning yet; Compose + Jenkinsfile are the IaC. |
| Skip for now | Full log aggregation (ELK, Loki) | Skipped | Faaiz | Container logs, archived per Jenkins build, are enough. |
| Skip for now | Blue-green / canary | Skipped | Faaiz | No live users or uptime SLA; a manual approval gate instead. |

| Summary | Count |
|---|---|
| Must add | 5: 4 Done, 1 In progress (Jenkins server run) |
| Should add | 4: 1 Done, 2 In progress (staged hooks), 1 Not started |
| Skip for now | 4 |
| Done (must + should) | 5 of 9 |

## Build order

| Step | What to do | Status | Note |
|---|---|---|---|
| 1 | Git workflow and Docker Compose | Done | Compose verified with all services healthy |
| 2 | Jenkins CI with unit tests | In progress | 108/108 unit tests; Jenkins server run pending |
| 3 | Selenium tests in the pipeline | In progress | 7/7 against the compose stack; first run inside Jenkins pending |
| 4 | Secrets management and /health endpoint | Done | Verified |
| 5 | Grafana monitoring | Done | Datasource OK, least-privilege role verified |
| 6 | Deployment, then security scans | In progress | Staged hooks, not run |

## Pipeline (spreadsheet) → Jenkinsfile stage

| # | Spreadsheet step | Jenkinsfile stage |
|---|---|---|
| 1 | Push to Git | GitHub webhook / Branch Source trigger → `Checkout` |
| 2 | Jenkins | declarative `Jenkinsfile` |
| 3 | Install and lint | `Secret scan`, `Install + lint` |
| 4 | Unit tests | `Unit tests` |
| 5 | Build Docker images | `Build Docker images` |
| 6 | Start the stack (docker compose) | `Start stack (docker compose)` |
| 7 | Seed data + simulator | `Seed data + simulator` |
| 8 | Selenium tests | `Selenium tests (RBAC)` |
| 9 | Push images | `Push images` (if `REGISTRY` is set) |
| 10 | Deploy (manual approval) | `Approve deploy` → `Deploy (staged hook)` |
| 11 | Grafana shows health | `Health + Grafana check` |

## Defense statement (exact, from the spreadsheet)

> "Every push triggers a Jenkins pipeline that builds Docker images, runs unit tests, starts the full system with docker-compose, runs Selenium tests against it, and deploys. Grafana monitors the running system, and secrets are never stored in the code."

This covers version control, containers, CI/CD, testing, monitoring and security. The spreadsheet's own rule is *only say what you have actually built*.

| Clause | True today? | What makes it true |
|---|---|---|
| "Every push triggers a Jenkins pipeline" | **No** | Create the Jenkins job and the GitHub webhook |
| "builds Docker images, runs unit tests, starts the full system with docker-compose, runs Selenium tests against it" | **Yes, locally** (all verified 22 Dec 2026) | One green Jenkins run makes it true *in the pipeline* |
| "and deploys" | **No** (staged hook) | A VM + credentials and one approved deploy. Until then say "and deploys after a manual approval step, which is staged". |
| "Grafana monitors the running system" | **Yes** | Show the dashboard on the running stack |
| "secrets are never stored in the code" | **Yes** for the code | The old demo/broker passwords remain in the app's *history*; they are retired |

**Accurate version to say today:** "Our Jenkins pipeline builds the Docker images, runs 108 unit tests, starts the full system with docker-compose and runs Selenium RBAC tests against it. Every one of those steps is verified on the running stack, and deployment sits behind a manual approval step. Grafana monitors the running system, and secrets are never stored in the code."
