# SmithersNetwork

Modular infrastructure for private game servers and small web services using Docker Compose. A central entry point orchestrates the stack while individual services remain independently configurable and can be started on demand.

## Architecture

| Module | Responsibilities |
| --- | --- |
| [infra](infra/docker-compose.yml) | Traefik (reverse proxy), Beszel (monitoring), internal Docker API proxies |
| [games](infra/games/) | Factorio and 7 Days to Die |
| [minecraft](infra/minecraft/) | GregTech: New Horizons (GTNH) and All the Mods 10 (ATM10) |
| [services](infra/services/) | Obsidian LiveSync / CouchDB |
| [smithers-panel](infra/smithers-panel/) | Management interface, backend, MariaDB; dedicated Dockerfiles |
| [runner](infra/runner/) | Reserved for an optional CI runner; inactive |
| [backup](infra/backup/) | Restic and Backrest (optional); production backup jobs after restoration |

    infra/
      docker-compose.yml            # Central Compose entry point
      .env.dev.example
      .env.prod.example
      traefik/                     # Additional proxy configuration
      games/
        docker-compose.yml
        .env.*.example
      minecraft/
        docker-compose.yml
        .env.*.example
      services/
        docker-compose.yml
        .env.*.example
      smithers-panel/
        docker-compose.yml
        .env.*.example
        backend/
        frontend/
        tests/
      runner/
      backup/
      data/                        # Local only, never committed

Compose includes, separate project and network names, and environment-specific data paths form a shared structure. Game servers start only on demand through profiles.

## Quick start (DEV)

Prerequisites: Docker Engine or Docker Desktop in Linux container mode, Docker Compose with include support, Git, PowerShell 7 on Windows, or Bash and OpenSSL on Linux.

After cloning the repository, run from the project directory:

Windows (PowerShell):

    cd infra
    .\Initialize-Env.ps1 -Environment dev
    docker compose --env-file .env.dev --profile "*" config --quiet
    docker compose --env-file .env.dev up -d

Linux:

    cd infra
    bash ./init-env.sh dev
    docker compose --env-file .env.dev --profile "*" config --quiet
    docker compose --env-file .env.dev up -d

Open https://panel.dev.localhost:8443, https://obsidian.dev.localhost:8443, or https://monitor.dev.localhost:8443 locally. DEV uses a self-signed certificate. Discord OAuth and the Beszel agent require additional configuration; the base stack runs without game servers.

## Environments

- **DEV:** local workstation, loopback ports, fresh test data.
- **PROD:** production Linux host; real domains, DNS, credentials, and data are configured locally.

Each environment has its own root environment file and module-specific environment files. Initialization copies only missing files from the provided templates. Replace production placeholders such as panel.example.com before enabling the corresponding route.

## Host provisioning with Ansible

[Ansible host provisioning](ansible/README.md): reproducible user, SSH, firewall, and Docker setup. Run the playbooks deliberately and follow the documented verification gates. The production Compose deployment remains a separate step.

## Operations and documentation

- [Operations guide](infra/README.md): profiles, ports, configuration, data paths, and restoration.
- [Security and deployment checklist](SECURITY.md): requirements before public production operation.
- Module READMEs for [Traefik](infra/traefik/README.md), [Games](infra/games/README.md), [Minecraft](infra/minecraft/README.md), [Runner](infra/runner/README.md), and [Backup](infra/backup/README.md).
- [Smithers MOTD](ansible/motd/README.md): optional SSH login dashboard.

Example: start an optional game server and stop it later:

    docker compose --env-file .env.dev up -d gtnh
    docker compose --env-file .env.dev stop gtnh

Do not start all large game servers simultaneously until resources and versions have been verified.

## Language convention

Use English for documentation, source code, comments, configuration examples, script messages, and commit messages. Maintain one English version rather than duplicate German and English documentation.

## What must never be committed?

Real .env files, actual deployment domains, credentials, game saves, persistent data, databases, certificates, backups, private inventories, and historical server data. Only scaffolding, project source code, templates, and general documentation are tracked. The .gitignore covers common paths; inspect the actual staged files before every commit. Never include real secrets in commit messages, issues, or screenshots.

This repository is a development and migration scaffold, not an unverified production-ready deployment release. Complete the checklist before starting production.
