# DevOps plan: status tracker

This is a cleaned-up copy of `Acoustic_Sense_DevOps_Plan.xlsx` (sheets *DevOps Concepts*, *Build Order*, *Defense Statement*), kept in Git so reviewers can check progress. It has no personal data or credentials. The status reflects branch `feat/devops-must-haves` on 22 Dec 2026.

**Status key:** **Done** = built and verified · **Done (container run pending)** = built and verified, except the `docker compose up` run that is blocked on disk space (see [DEVOPS.md](DEVOPS.md#verification-record-22-dec-2026)) · **Staged** = optional hook, off by default · **Not started** · **Skipped**.

## DevOps concepts

| Priority | Concept | Why the project needs it | Status | Owner | Evidence |
|---|---|---|---|---|---|
| Must add | Git workflow (branches, pull requests) | Two people work on connected parts; the MQTT message format must stay in sync | **Done** | Faaiz (rules), Hamza (branch protection on app repo) | `devops-kit/CONTRIBUTING.md`, `.github/CODEOWNERS`, PR template, `tests/contract/mqtt-contract.test.ts` |
| Must add | Docker and docker-compose | 5+ parts started the same way on any laptop with one command | **Done (container run pending)** | Faaiz | `devops-kit/docker-compose.yml` (db, mosquitto, app, nginx, grafana, backup + sim/e2e profiles), healthchecks, named volumes, restart policies |
| Must add | CI pipeline (Jenkins) | Every change built and tested automatically | **Done (Jenkins server run pending)** | Faaiz | `devops-kit/Jenkinsfile` |
| Must add | Automated testing (unit + Selenium) | Proves the role rules still hold after each change | **Done** | Faaiz (Selenium, contract), Hamza (unit) | 108 Vitest tests; `tests/selenium/test_rbac.py`, 7/7 passed in Chrome |
| Must add | Config and secrets management | Passwords, tokens and MQTT credentials kept out of the code | **Done** | Faaiz | `lib/server/env.ts`, `patches/0001-…`, env templates, `gen-env.mjs`, `check-secrets.sh`, Jenkins credential bindings |
| Should add | Monitoring (Grafana + /health) | A monitoring project should monitor itself | **Staged** (built, non-blocking check) | Faaiz | `app/api/health/route.ts`, `grafana/` provisioning + dashboard |
| Should add | Continuous deployment (VM / EC2) | Full path from code to a running system, with manual approval | **Staged** | Faaiz | Jenkinsfile stages *Approve deploy* + *Deploy (staged hook)* (needs `DEPLOY_HOST` and credentials) |
| Should add | Model and config versioning | `model_int8.tflite`, thresholds and MFCC settings must match the firmware | **Not started** | Hamza + Faaiz | Plan in DEVOPS.md: `model/manifest.json` checked by the contract test |
| Should add | Security scanning (npm audit, pip-audit, image scan) | Finds known vulnerable dependencies cheaply | **Staged** | Faaiz | Jenkins parameter `RUN_SECURITY_SCANS` |
| Skip for now | Kubernetes | Too heavy for one demo server | Skipped | – | DEVOPS.md > Skipped for now |
| Skip for now | Terraform / full IaC | Only worth it for AWS; Compose already counts as IaC | Skipped | – | " |
| Skip for now | Full log aggregation (ELK, Loki) | Structured container logs are enough at this scale | Skipped | – | " |
| Skip for now | Blue-green / canary | No live users or uptime requirement | Skipped | – | " |

| Summary | Count |
|---|---|
| Must add | 5 (5 done; container run and Jenkins server run pending) |
| Should add | 4 (3 staged, 1 not started) |
| Skip for now | 4 |

## Build order

| Step | What to do | Concepts covered | Status |
|---|---|---|---|
| 1 | Git workflow and Docker Compose | Git workflow; Docker and docker-compose | Done |
| 2 | Jenkins CI with unit tests | CI pipeline; Automated testing | Done (pipeline file; server run pending) |
| 3 | Selenium tests in the pipeline | Automated testing | Done |
| 4 | Secrets management and /health endpoint | Config and secrets; Monitoring | Done |
| 5 | Grafana monitoring | Monitoring | Staged (provisioned; container run pending) |
| 6 | Deployment, then security scans | Continuous deployment; Security scanning | Staged hooks |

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

This covers version control, containers, CI/CD, testing, monitoring and security.

The spreadsheet's own rule: *only say what you have actually built.* Before the defense, make each clause true on the demo machine:

| Clause | True when |
|---|---|
| "Every push triggers a Jenkins pipeline" | The Jenkins job exists and the GitHub webhook is configured |
| "builds Docker images … starts the full system … runs Selenium tests" | One green Jenkins run (or the local demo commands in README) |
| "and deploys" | `DEPLOY_HOST` and the deploy credentials are set, and the approved deploy ran once. Otherwise say "and deploys after a manual approval step, which is staged". |
| "Grafana monitors the running system" | `docker compose up` with Grafana healthy, and the dashboard shown |
| "secrets are never stored in the code" | True now: `check-secrets.sh` is clean and every secret comes from `.env` or Jenkins credentials. The old demo password is still in the app repo's history, so it has been retired. |
