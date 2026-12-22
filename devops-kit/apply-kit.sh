#!/bin/sh
# Applies the DevOps kit to a clone of the app repository (ViRus06-R/Acoustic_sense).
#   sh devops-kit/apply-kit.sh <path-to-app-clone>
# 1. copies the kit's files into the app (new files only: infra, CI, tests, lib/server/env.ts, /api/health)
# 2. applies patches/*.patch (small edits to existing app files: env validation, no hard-coded secrets)
# 3. appends gitignore-additions.txt to the app's .gitignore (once)
# Safe to review afterwards with `git -C <app> status` and `git -C <app> diff`. Used by the Jenkinsfile.
set -eu
KIT=$(cd "$(dirname "$0")" && pwd)
APP=$(cd "${1:?usage: apply-kit.sh <path-to-app-clone>}" && pwd)
[ -f "$APP/package.json" ] && [ -d "$APP/lib/server" ] || { echo "apply-kit: $APP is not the Acoustic Sense app repo" >&2; exit 1; }

# 1. overlay (everything except the kit's own tooling)
( cd "$KIT" && tar -cf - --exclude=./patches --exclude=./apply-kit.sh --exclude=./gitignore-additions.txt . ) | ( cd "$APP" && tar -xf - )

# 2. edits to existing files. --3way falls back to a merge if the app moved on since the pinned commit.
for p in "$KIT"/patches/*.patch; do
  [ -f "$p" ] || continue
  if git -C "$APP" apply --check --ignore-whitespace "$p" 2>/dev/null; then
    git -C "$APP" apply --ignore-whitespace "$p"
  elif git -C "$APP" apply --check --reverse --ignore-whitespace "$p" 2>/dev/null; then
    echo "apply-kit: $(basename "$p") already applied"
  else
    git -C "$APP" apply --3way --ignore-whitespace "$p"
  fi
done

# 3. .gitignore rules for secrets, dumps and CI artifacts
grep -qF -- '# --- Acoustic Sense DevOps kit ---' "$APP/.gitignore" 2>/dev/null || cat "$KIT/gitignore-additions.txt" >> "$APP/.gitignore"

chmod +x "$APP/scripts/ci/check-secrets.sh" "$APP/mosquitto/docker-entrypoint.sh" "$APP/db/init/10-grafana-readonly.sh" "$APP/nginx/gen-cert.sh" 2>/dev/null || true
echo "apply-kit: done. Next: cd $APP && node scripts/ci/gen-env.mjs && docker compose up -d --build --wait"
