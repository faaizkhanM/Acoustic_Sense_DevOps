# Handoff: DevOps kit in `ViRus06-R/Acoustic_sense`

> **Status (22 Dec 2026): merged.** `ci/devops-must-haves` was merged into `main` as `25e7dbe` (`--no-ff`) by Faaiz after a full verification run (lint, typecheck, 108/108, secret scan, compose stack healthy, Selenium RBAC 7/7, Grafana via `grafana_ro`). Branch protection was not yet on and `gh` was not signed in, so no PR review happened. **Hamza: please review the merge after the fact** using the checklist below, then switch on branch protection so that from now on changes to `main` go through a PR.

**For:** Muhammad Hamza (`ViRus06-R`, repository owner) · **From:** Faaiz Khan (`faaizkhanM`)

## What is waiting

| Item | Value |
|---|---|
| Branch | `ci/devops-must-haves` (pushed to `ViRus06-R/Acoustic_sense`) |
| Base | `main` @ `a29c0a8` |
| Merged as | `25e7dbe` on `main`: <https://github.com/ViRus06-R/Acoustic_sense/commit/25e7dbe> |
| Source of the change | `devops-kit/` in [faaizkhanM/Acoustic_Sense_DevOps](https://github.com/faaizkhanM/Acoustic_Sense_DevOps), applied with `sh devops-kit/apply-kit.sh` |
| Size | 2 commits (`d059ebb` kit, `9b745d5` reliability fixes from the full-stack run); 48 files, +2072 / −41 |

**What it adds:** a Docker Compose stack (db, mosquitto with auth and ACL, app, nginx, grafana, backup), a Jenkinsfile, Selenium RBAC tests, MQTT contract and env-validation unit tests, `lib/server/env.ts`, `/api/health`, CODEOWNERS, a PR template, CONTRIBUTING and `.gitattributes`.

**What it changes in existing files:**
- No secret has a default in code any more. `DEMO_PASSWORD`, `MQTT_PASSWORD` and `SIM_MQTT_PASSWORD` come from the environment only, so `npm run seed` now needs `DEMO_PASSWORD` in `.env.local`.
- `DATABASE_URL` goes through `databaseUrl()`.

**What it leaves unchanged:** API routes, MQTT payloads and the UI.

## Review checklist for Hamza

1. `git fetch origin && git switch ci/devops-must-haves && npm ci`
2. `npm run lint && npx next typegen && npm run typecheck && npx vitest run` should report 108 tests passing.
3. `sh scripts/ci/check-secrets.sh .` should end with `SECRET-SCAN: OK`.
4. Add `DEMO_PASSWORD=<12+ chars with a number and a symbol, no # or $>` to `.env.local`, then confirm the local demo still works (`npm run db`, `npm run broker`, `npm run seed -- --reset`, `npm run dev`).
5. Optional: run the full stack with `node scripts/ci/gen-env.mjs && docker compose up -d --build --wait` (see the DevOps repo README). Faaiz verified it on 22 Dec 2026: all services healthy, and Selenium RBAC 7/7 inside the compose `e2e` profile.
6. Already merged (`25e7dbe`). If you find a problem, open a `fix/` branch and PR; don't rewrite `main`.

## Not in this PR: the GitHub Actions mirror

`.github/workflows/ci.yml` was held back. GitHub refused the push because the OAuth token used had no `workflow` scope. Jenkins is the main pipeline, so nothing depends on this file. To add it later, from an account whose token has the `workflow` scope:

```bash
gh auth refresh -h github.com -s workflow      # or sign in again with Git Credential Manager
mkdir -p .github/workflows
cp ../Acoustic_Sense_DevOps/devops-kit/.github/workflows/ci.yml .github/workflows/ci.yml
git add .github/workflows/ci.yml && git commit -m "ci: add GitHub Actions mirror of the core checks"
git push
```

## Branch protection for `main` (owner only, one time)

Go to **Settings → Branches → Add branch protection rule**, set the branch name pattern to `main`, and turn on:

- [x] Require a pull request before merging
  - [x] Require approvals: **1**
  - [x] Dismiss stale pull request approvals when new commits are pushed
  - [x] Require review from Code Owners (`.github/CODEOWNERS` makes the other person review contract files)
- [x] Require status checks to pass before merging. Add the Jenkins status once the job reports to GitHub (GitHub Branch Source plugin), and the `CI` Actions checks if the mirror is added.
- [x] Require conversation resolution before merging
- [x] Do not allow bypassing the above settings
- [ ] Allow force pushes: **off**. Allow deletions: **off**.

Also give `faaizkhanM` the **Write** role under Settings → Collaborators, if it isn't already set.

## Secrets to rotate or retire

The old demo-password default and the two broker fallback passwords (backend, simulator) stay in this repo's public history (`a29c0a8`). Don't use them on any real deployment. Every environment should generate its own values with `node scripts/ci/gen-env.mjs`.
