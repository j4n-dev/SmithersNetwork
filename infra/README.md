# Operations – one central Compose entry point

Working directory: the infra directory in the checkout. Docker Compose with include support; no Docker Swarm or Kubernetes.

## After a fresh Git clone

Windows: run .\Initialize-Env.ps1 -Environment dev. Linux: run bash ./init-env.sh prod (or dev). The scripts copy only missing environment files and generate local random values for DEV. Existing files are never overwritten. Real hosts and secrets belong in locally ignored files, not .example templates. In PROD, only enable web routes after configuring DNS, TLS, and authentication.

## Commands

Use the current Compose configuration as the service inventory. Replace your-service and your-profile with actual keys listed by these commands:

    cd infra
    docker compose --env-file .env.dev --profile "*" config --quiet
    docker compose --env-file .env.dev --profile "*" config --services
    docker compose --env-file .env.dev --profile "*" config --profiles
    docker compose --env-file .env.dev up -d
    docker compose --env-file .env.dev --profile your-profile up -d
    docker compose --env-file .env.dev up -d your-service
    docker compose --env-file .env.dev stop your-service
    docker compose --env-file .env.dev --profile "*" ps -a

Use .env.dev or .env.prod as appropriate on the corresponding host. Do not set conflicting COMPOSE_PROJECT_NAME or ENVIRONMENT shell variables because they can override the root environment files. DEV and PROD must never share project names or bind-mount paths. **Do not run down -v** when persistent data is present.

The base stack includes the shared proxy, monitoring hub, and applications declared without profiles. Game servers, monitoring agents, the separately maintained panel, and backup administration are optional. A reserved runner is not an active service. The current service and profile lists are derived from Compose rather than duplicated in this document.

## Modules

- [Games](games/README.md): non-Minecraft game servers.
- [Minecraft](minecraft/README.md): Minecraft servers and modpacks.
- [Services](services/README.md): general applications and supporting services.
- [Traefik](traefik/README.md): proxy static configuration and TLS.
- [Smithers Panel](smithers-panel/README.md): optional portal integration with a separate private application checkout.
- [Backup](backup/README.md): Restic/Backrest backup infrastructure.
- [Runner](runner/README.md): reserved runner integration.

## Environments, ports, and routes

DEV uses loopback host bindings and self-signed web certificates by default. Configure a trusted local CA certificate if required. PROD uses the host bindings and TLS settings from the locally configured environment files. The actual public port and host inventory is defined by the root and module Compose files and the respective environment values. Do not copy a fixed port list into this README.

Before adding or exposing a service, follow the [service integration guide](../docs/adding-a-service.md). Select the correct HTTP, TCP, UDP, or direct publishing approach, test all required ports, and verify provider and Docker-aware firewall filtering for IPv4 and IPv6. UFW alone is not sufficient for published Docker ports. Keep management interfaces and data services private. Public web routes must be disabled until their DNS, TLS, and authentication settings are deliberately activated.

## Before the first startup

- Use local DEV configuration and test data for development; never import live secrets or worlds. Real .env.* files are ignored, and .example files contain no generated secrets.
- Configure authentication and access per service using its environment file. If restoring an encrypted database or existing application state, retain the original encryption key or perform the required migration; never assume freshly generated credentials can unlock existing encrypted fields.
- Panel: provision the approved external source checkout and review its compatibility with this module. Configure the separate Discord OAuth callback, database and JWT settings, and service permissions before activating the optional panel profile. See its [module documentation](smithers-panel/README.md).
- Monitoring: set up the hub account and agent credentials if the agent is needed. The hub and agent use a project-specific socket volume; the agent uses a private Docker API proxy. Under Docker Desktop, host metrics mainly describe the Linux VM, not all physical Windows resources; container metrics are the primary DEV test.
- Games: verify server and modpack versions, installer/API credentials where applicable, save formats, player/operator lists, memory and disk requirements. Use explicit profiles, not --profile "*" with up. Keep RCON private.
- In PROD, populate only the required genuine local values (ACME email and scoped DNS token, service credentials, DB/JWT/OAuth/RCON or installer keys where applicable). Check data ACLs, DNS, backup/recovery, firewall and health checks; enable public routes deliberately.

## Data paths and restoration

Use the actual bind mounts and named volumes in the service definitions. The general pattern is data/<environment>/<service>/ within the relevant module, with service-specific subdirectories as needed; central infrastructure uses infra/data/<environment>/.

- Keep DEV and PROD persistence entirely separate. Validate source paths, archive contents, UID/GID and permissions against the actual image before restoration.
- Extract Linux TAR archives on Linux; retain source archives separately and compare SHA-256 checksums. Delete only after backup and restore checks; never test directly against production data.
- Use application-consistent backup methods. Stop a service as necessary to avoid corrupting its data or world during backup. For databases, prefer logical exports and restores where supported.
- The panel's configured container-side mount paths must agree with the service metadata in its own application database and backup plans. Rediscover and authorize generated container names as needed; test restore end to end before enabling it.
- Do not start production containers while an offline restore is running.

See the [backup guide](backup/README.md) for retention, separate repositories, consistent restores, and external copies.

## Validation

After initializing both environments on Windows:

    .\Validate-Compose.ps1

On Linux:

    for env in dev prod; do
      bash ./init-env.sh "$env"
      docker compose --env-file ".env.$env" --profile "*" config --quiet || break
    done

These tests validate Compose configuration only, not production operation. An external source checkout is required to build the optional panel, so review and test that separately when it is available. Before deployment, see the [security and deployment checklist](../SECURITY.md). For new services, follow [the integration guide](../docs/adding-a-service.md).
