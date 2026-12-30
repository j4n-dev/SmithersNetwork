# Operations – one central Compose entry point

Working directory: the infra directory in the checkout. Docker Compose with include support; no Docker Swarm or Kubernetes.

## After a fresh Git clone

Windows: .\Initialize-Env.ps1 -Environment dev. Linux: bash ./init-env.sh prod (or dev). The scripts copy only missing environment files and generate local random values for DEV. Existing files are never overwritten. Real hosts and secrets belong in locally ignored files, not .example templates. In PROD, only enable web routes after configuring DNS, TLS, and authentication.

## Commands

```powershell
cd infra
docker compose --env-file .env.dev --profile "*" config --quiet
docker compose --env-file .env.dev config --services
docker compose --env-file .env.dev up -d
docker compose --env-file .env.dev --profile atm10 up -d
docker compose --env-file .env.dev up -d gtnh
docker compose --env-file .env.dev stop gtnh
docker compose --env-file .env.dev --profile "*" ps -a
```

Use .env.dev or .env.prod as appropriate on the corresponding host. Do not set conflicting COMPOSE_PROJECT_NAME or ENVIRONMENT shell variables because they can override the root environment files. DEV and PROD must never share project names or bind-mount paths. **Do not run down -v** when persistent data is present. Compose profiles keep definitions within the same project without starting optional game servers automatically.

Base: app-proxy, traefik-socket-proxy, beszel, obsidian-livesync, and panel (DB/socket/backend/frontend). Optional: factorio, 7dtd, gtnh, atm10, beszel-agent (including its metrics socket proxy), backup (Backrest), and backup-cli. The runner is reserved only; it is not defined as an active service.

## Environments and ports

| | DEV (local) | PROD |
|---|---:|---:|
| HTTP / HTTPS | 8080 / 8443 | 80 / 443 |
| GTNH | 25569 | 25569 |
| ATM10 | 25567 | 25567 |
| Factorio UDP | 34197 | 34197 |
| 7DTD TCP / UDP | 26900 / 26900–26902 | 26900 / 26900–26902 |
| Beszel Hub local port | 8090 | 28090 |

DEV web hosts: https://panel.dev.localhost:8443, https://obsidian.dev.localhost:8443, https://monitor.dev.localhost:8443. Traefik supplies a certificate that is not publicly trusted in DEV by default; configure a trusted local CA certificate later if needed.

## Before the first startup

- Edit only DEV files for local testing. Local database, CouchDB, JWT, and RCON secrets are generated randomly; no real production values are imported. .env.* files are ignored; .example files contain no generated secrets.
- Panel: configure a separate Discord OAuth application with the exact DISCORD_REDIRECT_URI from .env.dev, and enter the client ID/secret and your Discord ID. The frontend can be displayed before this configuration, but login cannot work. In PROD, retain the original JWT_SECRET if existing encrypted RCON database fields must be preserved, or re-enter the RCON passwords. Do not blindly use the old database with a new JWT_SECRET.
- Beszel: first open the hub using the DEV port and create an admin account. Add System, use /beszel_socket/beszel.sock, set KEY/TOKEN in the root .env.dev, and run docker compose --env-file .env.dev --profile beszel-agent up -d. The agent and hub share a project-specific socket volume; the agent uses a private Docker API proxy. Under Docker Desktop, host metrics mainly describe the Linux VM, not all physical Windows resources; container metrics are the primary DEV test.
- Factorio: configure credentials/token only if necessary and verify the save name. ATM10 requires the actual CurseForge API key; set player lists/OPS separately for each Minecraft environment. Do not publish RCON. Never use live production worlds in DEV.
- 7DTD and Minecraft may install/update game files and require substantial RAM and disk space. Start specific profiles first, not --profile "*" with up.
- In the PROD templates, real secrets are intentionally blank and web routes for Obsidian/panel/Beszel/dashboard are disabled. Before the first production startup, configure the ACME email and Cloudflare DNS token in traefik/.env.prod, plus DB/JWT/Discord, CouchDB, RCON, and Factorio/CurseForge values as required per service. Check ACLs/DNS, backup/restore, firewall, and health checks; enable public routes deliberately. Docker firewall behavior can bypass UFW rules.

## Data paths and restoration

| Service | Target path relative to infra/ (PROD) |
|---|---|
| Traefik | data/prod/traefik |
| Beszel | data/prod/beszel |
| Factorio | games/data/prod/factorio |
| 7DTD | games/data/prod/7dtd/{serverfiles,saves,lgsm-config,log,backups} |
| GTNH | minecraft/data/prod/gtnh/data |
| ATM10 | minecraft/data/prod/atm10/{data,extramods} |
| Obsidian | services/data/prod/obsidian/{data,config} |
| MariaDB | Named, project-specific mariadb-data volume; logical dump/restore recommended |

For DEV, replace prod with dev. Verify the actual source paths, file permissions, and UID/GID before restoration. Extract Linux TAR archives on Linux; retain source archives separately and compare checksums. Delete data only after completing backup and restore testing. Stop containers as needed to create application-consistent backups. Never test directly against production data.

The panel mounts retain the existing absolute Minecraft paths within the backend container (for the service database). Generated container names must be rediscovered and authorized in the panel. Panel backup and restore have not been tested end to end for every game save.

## Validation

After initializing both environments on Windows:

    .\Validate-Compose.ps1

On Linux:

    for env in dev prod; do
      bash ./init-env.sh "$env"
      docker compose --env-file ".env.$env" --profile "*" config --quiet || break
    done

These tests validate Compose configuration only, not production operation. Before deployment, see the [security and deployment checklist](../SECURITY.md).
