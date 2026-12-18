# Acoustic Sense: DevOps

Container, reverse-proxy and CI setup for **Acoustic Sense**, an edge-ML industrial acoustic health monitor. This is a final-year project at COMSATS University Islamabad, Wah Campus, by Faaiz Khan and Muhammad Hamza.

This repository holds the deployment layer for the web dashboard in [ViRus06-R/Acoustic_sense](https://github.com/ViRus06-R/Acoustic_sense). It covers the SRDS requirements for Docker deployment:

- **OE-5 / POR-2:** run on any Linux host with Docker.
- **MNT-3:** start the backend, broker and database with a single Docker Compose command.
- **AVL-1:** automatic restarts and daily database backups.

## Contents

```
devops-kit/
├── Dockerfile                 Next.js app image: Node 24, non-root user, healthcheck
├── .dockerignore
├── docker-compose.yml         db · mosquitto · app · nginx · backup
├── .env.docker.example        required settings (copy to .env)
├── nginx/
│   ├── nginx.conf             HTTP→HTTPS, TLS 1.2/1.3, X-Forwarded-For overwrite, SSE on /api/stream
│   └── gen-cert.sh            self-signed certificate on first start (demo)
├── mosquitto/mosquitto.conf   Eclipse Mosquitto 2, persistence on
├── .github/workflows/ci.yml   lint → typecheck → test → Docker build → compose check
└── gitignore-additions.txt    lines to append to the app repo's .gitignore
VIVA_DEVOPS_AUDIT.md           repo-vs-SRDS audit, test evidence and demo script
```

## Architecture

```
                 :80 / :443 (only public ports)
Browser ──HTTPS──▶ nginx ──HTTP──▶ app:3000 ──SQL──▶ db:5432 (Postgres 17)
                                      ▲                 │
ESP32-S3 / simulator ──MQTT──▶ mosquitto:1883           └──▶ backup (daily pg_dump → ./backups)
```

| Service | Image | Restart | Healthcheck | Persistence |
|---|---|---|---|---|
| `db` | `postgres:17-alpine` | unless-stopped | `pg_isready` | volume `pgdata` |
| `mosquitto` | `eclipse-mosquitto:2` | unless-stopped | `$SYS` subscribe | volume `mosq_data`, config bind mount |
| `app` | `acoustic-sense/app:<tag>` | unless-stopped | `GET /api/public/branding` | volume `devmail` |
| `nginx` | `nginx:1.27-alpine` | unless-stopped | — | volume `certs`, config bind mount |
| `backup` | `postgres:17-alpine` | unless-stopped | — | bind mount `./backups` (7-day retention) |

The app and the database are reachable only on the internal Docker network. Mosquitto's port 1883 is published on `127.0.0.1`, so a simulator on the host can connect.

## Usage

Copy the kit into a clone of the app repository and start the stack. The examples use PowerShell:

```powershell
git clone https://github.com/ViRus06-R/Acoustic_sense.git; cd Acoustic_sense
robocopy <path-to-this-repo>\devops-kit . /E
Get-Content gitignore-additions.txt | Add-Content .gitignore; Remove-Item gitignore-additions.txt

Copy-Item .env.docker.example .env
# Set POSTGRES_PASSWORD, and set AUTH_SECRET (32+ chars) to the output of:
node -e "console.log(require('crypto').randomBytes(48).toString('base64url'))"

docker compose up -d --build
docker compose exec app npm run seed -- --reset      # demo data (optional)
```

Then open <https://localhost> and accept the self-signed certificate warning.

**Broker host:** the app stores its MQTT host in the database, and the default is `127.0.0.1`. Set it to `mosquitto` in **Settings > MQTT and broker**, or run this from Git Bash:

```bash
docker compose exec db psql -U postgres -d acoustic_sense -c "INSERT INTO settings(key,value) VALUES ('broker','{\"host\":\"mosquitto\"}') ON CONFLICT (key) DO UPDATE SET value = settings.value || EXCLUDED.value;"
docker compose restart app
```

To send simulated node data:

```bash
python -m pip install paho-mqtt
python scripts/simulator.py
```

## Verified

Tested with Docker 29.8 and Compose 5.5 against app commit `a29c0a8`:

- All five services start, and `db`, `mosquitto` and `app` report healthy.
- `http://localhost` redirects to HTTPS. HSTS and CSP headers are present, and port 3000 is not reachable from the host.
- Sign-in, the REST API and the Server-Sent Events stream all work through Nginx.
- A forged `X-Forwarded-For` header is ignored, and the audit log records the real client address.
- Simulator data flows through Mosquitto and the ingestion worker into PostgreSQL.
- A killed `app` container restarts automatically.
- Data survives `docker compose down` / `up`.
- A backup was written and restored successfully.
- CI steps run inside the image: lint and typecheck are clean, and all 88 tests pass.

## Not yet covered

- Mosquitto per-node ACLs and TLS on port 8883. See `docs/broker.md` in the app repo.
- CA-signed certificates. The demo uses a self-signed one.
- A separate ingestion-worker container. Ingestion currently runs inside the Next.js process.

## CI note

The workflow in `devops-kit/.github/workflows/ci.yml` needs the app's source code. It runs once copied into the app repository, not in this one.
