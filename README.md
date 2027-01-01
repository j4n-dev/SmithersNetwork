# SmithersNetwork

Modular infrastructure for private game servers and small web services using Docker Compose. A central entry point orchestrates the stack while individual services remain independently configurable and can be started on demand.

## Architecture

| Module | Responsibilities |
| --- | --- |
| [infra](infra/docker-compose.yml) | Traefik (reverse proxy), Beszel (monitoring), internal Docker API proxies |
| [games](infra/games/) | Non-Minecraft game servers |
| [minecraft](infra/minecraft/) | Minecraft servers and modpacks |
| [services](infra/services/) | General applications and supporting services, including an optional [status page](infra/services/status-page/README.md) |
| [smithers-panel](infra/smithers-panel/) | Optional management portal integration; source maintained separately |
| [runner](infra/runner/) | Reserved for an optional CI runner; inactive |
| [backup](infra/backup/) | Restic and Backrest (optional) |

    infra/
      docker-compose.yml            # Central Compose entry point
      check-env.sh                  # Read-only configuration preflight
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
        source/                    # external checkout, never committed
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
    bash ./check-env.sh dev
    docker compose --env-file .env.dev --profile "*" config --quiet
    docker compose --env-file .env.dev up -d

Open the configured DEV web hosts from the root and module environment files locally. DEV uses a self-signed certificate. Authentication and the monitoring agent may require additional setup. The base stack runs without optional game servers or the separately maintained panel.

## Environments

- **DEV:** local workstation, loopback ports, fresh test data.
- **PROD:** production Linux host; real domains, DNS, credentials, and data are configured locally. A new PROD environment also binds to loopback until you publish it deliberately; see [the first PROD start](infra/README.md#first-prod-start).

Each environment has its own root environment file and module-specific environment files. Initialization copies only missing files from the provided templates. Replace production placeholders such as panel.example.com before enabling the corresponding route.

Updating an existing checkout? Read [the upgrade notes](infra/README.md#upgrading-an-existing-checkout) first.

## Host provisioning with Ansible

[Ansible host provisioning](ansible/README.md): reproducible user, SSH, firewall, and Docker setup. Run the playbooks deliberately and follow the documented verification gates. The production Compose deployment remains a separate step.

## Operations and documentation

- [Operations guide](infra/README.md): profiles, ports, configuration, data paths, and restoration.
- [Security](SECURITY.md): reporting a vulnerability and requirements before public production operation.
- Module READMEs for [Traefik](infra/traefik/README.md), [Games](infra/games/README.md), [Minecraft](infra/minecraft/README.md), [Services](infra/services/README.md), [Smithers Panel](infra/smithers-panel/README.md), [Runner](infra/runner/README.md), and [Backup](infra/backup/README.md).
- [Smithers MOTD](ansible/motd/README.md): optional SSH login dashboard.
- [Adding a service](docs/adding-a-service.md): reusable architecture, routing, firewall, backup, testing, and deployment checklist.
- [Verification status](docs/verification-status.md): what has been tested, and what has not.
- [Agent instructions](AGENTS.md) and [Claude Code instructions](CLAUDE.md): shared engineering and safety conventions.

Example: list available services and profiles, then start or stop one selected service. Replace your-service with an actual service key:

    docker compose --env-file .env.dev --profile "*" config --services
    docker compose --env-file .env.dev --profile "*" config --profiles
    docker compose --env-file .env.dev up -d your-service
    docker compose --env-file .env.dev stop your-service

Do not start all large game servers simultaneously until resources and versions have been verified.

## Checking a change

From the repository root, on Linux or in Git Bash:

    bash tests/offline.sh

This works on a temporary copy. It covers script behavior, both Compose models, upgrades from older environment files and the ignore rules. It starts no containers and does not replace a DEV smoke test. Without Python 3, it skips the unit tests of the health reports; run them with python3 tests/test_status_health.py.

## Language convention

Use English for documentation, source code, comments, configuration examples, script messages, and commit messages. Maintain one English version rather than parallel translations.

## What must never be committed?

Real .env files, actual deployment domains, credentials, game saves, persistent data, databases, certificates, backups, private inventories, and historical server data. Only infrastructure code, templates, and general documentation are tracked. Separately maintained application source stays in its own repository. The .gitignore covers common paths; inspect the actual staged files before every commit. Never include real secrets in commit messages, issues, or screenshots.

This repository is a scaffold, not a verified production-ready release. Complete the [security checklist](SECURITY.md) before starting production.

## License

SmithersNetwork is licensed under the [MIT License](LICENSE).
