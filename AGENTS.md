# SmithersNetwork agent instructions

Read this file before changing the project. It applies to the entire repository. Additional service-specific instructions may supplement it, but must not weaken the security and data-preservation rules below.

## Project goals

- This repository contains infrastructure scaffolding for a single private Linux host and a local development workstation.
- Docker Compose is the single orchestration entry point. Keep the system lightweight; do not introduce Kubernetes, Swarm, or additional platforms unless explicitly requested.
- Keep documentation independent of the currently installed games and applications. The Compose definitions and environment templates are the source of truth for service names, ports, versions, and data paths.
- Use English only for documentation, code, comments, configuration examples, script messages, and commit messages. Respond to the owner in the language they prefer.

## Repository layout

- infra/docker-compose.yml: central Compose entry point, Traefik, monitoring, shared networks, and includes.
- infra/games/: game servers other than Minecraft; each is opt-in.
- infra/minecraft/: Minecraft servers and modpacks; each is opt-in.
- infra/services/: general applications and supporting services.
- infra/backup/: Restic/Backrest infrastructure, private repositories, and backup documentation.
- infra/smithers-panel/: infrastructure integration only. The application's source is maintained in a separate repository; never vendor or commit it here. The optional panel profile requires a reviewed local checkout.
- infra/runner/: reserved; do not enable a runner without a separate security decision.
- ansible/: host bootstrap/hardening and optional MOTD; production deployment and restoration are separate.

## Workflow for any new service

1. Read [the service integration guide](docs/adding-a-service.md), [operations](infra/README.md), and [security](SECURITY.md).
2. Inspect the module Compose files, root Compose, both environment templates, and existing network definitions. Confirm actual upstream support, license, container image, version, protocols, ports, mount paths, UID/GID, and resource requirements. Prefer official upstream documentation; do not invent values.
3. Propose the intended module, service/profile name, exposure model, data paths, backup plan, and necessary changes. Obtain approval for production deployment, network exposure, credentials, destructive migrations, or other consequential changes.
4. Implement a minimal, reversible scaffold. Preserve the central include model, DEV/PROD separation, environment-specific paths, existing data, and least-privilege networks. Update all affected templates and relevant documentation.
5. Run bash tests/offline.sh, validate both Compose configurations, and test the new service in an isolated DEV environment with disposable data and loopback ports. Report exactly what was tested and what remains unverified. Never place production secrets or worlds into a test environment.
6. Review the diff, stage only intended files, and verify that no credentials, private URLs/domains, backups, persistent data, application-source checkouts, or generated artifacts are staged. Use descriptive English commit messages. Do not push or deploy beyond the owner's authorization.

## Non-negotiable safeguards

- Never commit actual .env files, private repository credentials, private keys, live domains, databases, archives, local inventories, or persistent data. Use placeholder values in examples; keep real values local and ignored by Git.
- Never delete or overwrite persistent data, recursively change ownership, run docker compose down -v, prune volumes, or perform a production reset without explicit authorization, verified backups, and a rollback plan.
- Never start, restart, expose, or upgrade a production service without the relevant authorization. Never modify production data while an offline restore is in progress.
- Do not expose Docker sockets, databases, RCON, backup administration, or control interfaces publicly. A read-only Docker socket mount by itself is not a read-only API.
- Docker published ports can bypass UFW. Verify the provider/upstream firewall and host filter for IPv4 and IPv6 before any public exposure. Keep SSH access available.
- Never print rendered Compose configuration or secrets into public logs; use quiet validation and inspect specific non-sensitive fields.
- The panel is not a general shell or filesystem service. Any new managed service must use explicit service-level access, tested authorization, and limited mounts. Do not broaden the panel's Docker API or filesystem access by default.
- Keep game and private backups in separate encrypted Restic repositories. Do not enable pruning before external copies and a restore have been verified.
- Keep new environments closed by default: loopback binding, web routes off, whitelist on, EULA blank. A key missing from an existing environment file must keep its earlier behavior.
- Keep existing service definitions and private migration artifacts intact unless the owner explicitly requests a change. Prefer updating a single project-scoped source of truth over repeating service names in general documentation.
