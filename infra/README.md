# Operations – one central Compose entry point

Working directory: the infra directory in the checkout. Docker Compose with include support; no Docker Swarm or Kubernetes.

## After a fresh Git clone

Windows: run .\Initialize-Env.ps1 -Environment dev. Linux: run bash ./init-env.sh prod (or dev). The scripts copy only missing environment files and generate local random values for DEV. Existing files are never overwritten. Real hosts and secrets belong in locally ignored files, not .example templates. In PROD, only enable web routes after configuring DNS, TLS, and authentication.

Then check the base stack and each profile you intend to start (Linux or Git Bash). Replace your-profile with an actual profile, or use all:

    bash ./check-env.sh prod
    bash ./check-env.sh prod your-profile

The preflight is read-only. It names missing keys and paths, never prints values, and exits with status 1 if something required is missing. Compose validation does not do this: it accepts blank secrets. Profiles listed in COMPOSE_PROFILES in the root environment file are included automatically.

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

The base stack includes the shared proxy, monitoring hub, and applications declared without profiles. An application can also have a replica setting in its module environment file: 0 leaves it off, 1 starts it with the base stack. Game servers, monitoring agents, the separately maintained panel, and backup administration are optional. A reserved runner is not an active service.

## First PROD start

1. Initialize PROD, fill in only the values you need, and run the preflight.
2. Keep HOST_BIND=127.0.0.1 and start the base stack. Verify it locally or through an SSH tunnel.
3. Configure DNS and TLS, then enable individual web routes.
4. Verify the provider and Docker-aware host filters for IPv4 and IPv6. HOST_BIND applies to every proxy port, including the ports of games that are not running.
5. Set HOST_BIND=0.0.0.0 (or a specific address), rerun the preflight, and apply it with up -d. Test the ports from outside, including the ones that must stay closed.

Monitoring and backup administration always bind to loopback, regardless of HOST_BIND.

## Upgrading an existing checkout

Environment files are never rewritten, so existing settings such as HOST_BIND keep their values. Missing newer keys keep the earlier behavior:

| Key | If the key is missing |
| --- | --- |
| MINECRAFT_EULA | The earlier acceptance continues to apply. Add the key to make it explicit. |
| *_ENABLE_WHITELIST | The image default applies; without listed players the server may be open. |
| OBSIDIAN_REPLICAS | The service continues to start with the base stack. |
| RESTIC_REPO_PATH | The default repository below backup/data is used. The panel does not start if it is missing. |
| BACKUP_TIMEZONE | Europe/Berlin, as before. |
| BACKUP_STOP_PROOF_*, BACKUP_LEGACY_SNAPSHOT_IDS | No planned stop for 7 Days to Die, and no older snapshot is accepted. |
| PANEL_SOURCE_REVISION | The preflight warns in PROD and checks nothing. |
| STATUS_PAGE_*, VANILLAPLUS_* | Safe defaults: loopback map port, public routes off, whitelist on. |

These changes apply regardless of the environment files:

- The public Beszel route no longer serves the superuser interface or its login API. Use the loopback port through an SSH tunnel.
- The backup services no longer create missing repository, staging, or secret directories. Create them deliberately; see the [backup guide](backup/README.md).
- Backrest sees game data at /gameservers/<service>. Adjust existing plans that still use an earlier container path.
- Backrest and the panel also mount minecraft/data/<environment>/vanillaplus/data. Create the directory empty if you do not use that server; otherwise both refuse to start. The preflight names it.
- The hook script supports five steps. Plans with only the start and end hooks keep working, but a panel with snapshot trust refuses to restore their snapshots. See [consistent game backups](backup/README.md#consistent-game-backups).
- If you already added your own status-page or vanillaplus service locally, remove or rename it before updating. Compose rejects a duplicate service, and the configuration paths differ. Compare ports, mounts, UID and image before recreating anything.

Compare your local files with the current templates, run the preflight, and review the planned changes before applying an update.

## Modules

- [Games](games/README.md): non-Minecraft game servers.
- [Minecraft](minecraft/README.md): Minecraft servers and modpacks.
- [Services](services/README.md): general applications and supporting services.
- [Traefik](traefik/README.md): proxy static configuration and TLS.
- [Smithers Panel](smithers-panel/README.md): optional portal integration with an external application checkout.
- [Backup](backup/README.md): Restic/Backrest backup infrastructure.
- [Status page](services/status-page/README.md): optional public status page and health reports.
- [Runner](runner/README.md): reserved runner integration.

## Environments, ports, and routes

DEV uses loopback host bindings and self-signed web certificates by default. Configure a trusted local CA certificate if required. PROD uses the host bindings and TLS settings from the locally configured environment files. The actual public port and host inventory is defined by the root and module Compose files and the respective environment values. Do not copy a fixed port list into this README.

Before adding or exposing a service, follow the [service integration guide](../docs/adding-a-service.md). Select the correct HTTP, TCP, UDP, or direct publishing approach, test all required ports, and verify provider and Docker-aware firewall filtering for IPv4 and IPv6. UFW alone is not sufficient for published Docker ports. Keep management interfaces and data services private. Public web routes must be disabled until their DNS, TLS, and authentication settings are deliberately activated.

## Before the first startup

- Use local DEV configuration and test data for development; never import live secrets or worlds. Real .env.* files are ignored, and .example files contain no generated secrets.
- Put values containing a dollar sign, such as password hashes and some API keys, in single quotes. Compose otherwise treats the dollar sign as a variable reference.
- Configure authentication and access per service using its environment file. If restoring an encrypted database or existing application state, retain the original encryption key or perform the required migration; never assume freshly generated credentials can unlock existing encrypted fields.
- Panel: provision the approved external source checkout and review its compatibility with this module. Configure the separate Discord OAuth callback, database and JWT settings, and service permissions before activating the optional panel profile. See its [module documentation](smithers-panel/README.md).
- Monitoring: set up the hub account and agent credentials if the agent is needed. Automatic account creation and sharing all systems with all users are off by default; password login stays available. The hub and agent use a project-specific socket volume; the agent uses a private Docker API proxy. Under Docker Desktop, host metrics mainly describe the Linux VM, not all physical Windows resources; container metrics are the primary DEV test.
- Games: accept required license terms yourself, and verify server and modpack versions, installer/API credentials where applicable, save formats, player/operator lists, memory and disk requirements. Use explicit profiles, not --profile "*" with up. Keep RCON private.
- In PROD, populate only the required genuine local values (ACME email and scoped DNS token, service credentials, DB/JWT/OAuth/RCON or installer keys where applicable). Check data ACLs, DNS, backup/recovery, firewall and health checks; enable public routes deliberately.

## Data paths and restoration

Use the actual bind mounts and named volumes in the service definitions. The general pattern is data/<environment>/<service>/ within the relevant module, with service-specific subdirectories as needed; central infrastructure uses infra/data/<environment>/.

- Keep DEV and PROD persistence entirely separate. Validate source paths, archive contents, UID/GID and permissions against the actual image before restoration.
- Extract Linux TAR archives on Linux; retain source archives separately and compare SHA-256 checksums. Delete only after backup and restore checks; never test directly against production data.
- Use application-consistent backup methods. Stop a service as necessary to avoid corrupting its data or world during backup. For databases, prefer logical exports and restores where supported.
- The panel's configured container-side mount paths must agree with the service metadata in its own application database and backup plans. Rediscover and authorize generated container names as needed; test restore end to end before enabling it.
- Do not start production containers while an offline restore is running.

See the [backup guide](backup/README.md) for retention, separate repositories, consistent restores, and external copies.

## Image versions and pinning

The environment templates select image versions. A tag can be rebuilt upstream, so only a digest identifies one exact image. Some templates use a digest; others still use a tag. When maintaining a deployment:

1. Read the upstream release notes and test the update in DEV with a current backup.
2. Look up the digest of the tested tag with docker buildx imagetools inspect <image>:<tag>.
3. Set <image>:<tag>@sha256:<digest> in the local environment file.

Do not combine an image update with a game or modpack version change. An image digest does not pin game files or mods that are downloaded at startup.

## Validation

After initializing both environments on Windows:

    .\Validate-Compose.ps1

On Linux:

    for env in dev prod; do
      bash ./init-env.sh "$env"
      docker compose --env-file ".env.$env" --profile "*" config --quiet || break
    done

These tests validate Compose configuration only, not production operation. An external source checkout is required to build the optional panel, so review and test that separately when it is available. Repository changes can be checked with bash tests/offline.sh from the project root. The [verification status](../docs/verification-status.md) lists what has been tested beyond that. Before deployment, see the [security checklist](../SECURITY.md). For new services, follow [the integration guide](../docs/adding-a-service.md).
