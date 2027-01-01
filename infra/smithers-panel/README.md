# Smithers Panel infrastructure integration

The management portal is maintained in a **separate repository**. This module contains only the Compose integration and environment templates; application code, Dockerfiles and tests belong to that repository.

The panel is optional. The rest of SmithersNetwork works without it, and the panel profile cannot be built without a source checkout. If no public panel repository is linked here, the source is not publicly available yet and this module is for reference only.

Do not copy the panel's application source into SmithersNetwork or commit a nested checkout. Everything in this directory except the integration files is ignored by Git.

## Prepare the external source

From infra/smithers-panel, clone the panel repository into the ignored source directory and check out an explicitly reviewed revision:

    git clone <panel-repository-url> source
    git -C source checkout --detach <reviewed-commit>

For local development, PANEL_SOURCE_DIR in the module's ignored .env.dev can instead point to an existing local checkout. Use forward slashes for Windows paths, or a suitable absolute Linux path. The checkout must contain backend/Dockerfile, frontend/Dockerfile, and both files in ops/docker-socket-proxy. Do not deploy an unreviewed branch or a working tree that is still being edited.

### Pin the source

Set PANEL_SOURCE_REVISION to the full ID of the commit you reviewed. The preflight then fails if the checkout has another commit or local changes. A branch or tag name is not accepted, because it can move. A source archive has no commit to compare: leave the value blank, record the checksum of the archive, and expect the preflight warning.

The module needs a panel revision with the five backup hooks, snapshot trust and the planned stop. The [verification status](../../docs/verification-status.md) names the revisions it was prepared for and what is deployed. An older panel refuses the additional hook steps, and its health check on /internal/ready fails.

The panel's Dockerfiles pin their base images by digest. Build on the target or transfer the image, and record the image ID you deploy. This repository does not refer to prebuilt panel images.

If the repository requires authentication, use a dedicated read-only deploy key and verify the Git host's SSH key. Never put tokens, private keys or repository credentials into the infrastructure repository. Record the deployed revision privately. Verify that its API, configuration variables, database migrations, Dockerfile build arguments, routes, data paths, and backup integration match this module before building.

## Configure and run

Initialize the environment using the central scripts. Review only the local module .env.dev or .env.prod, including the source directory, Discord OAuth settings, database and JWT credentials. Authorization, restore hooks and per-service permissions must be tested before the panel is exposed. Maintain separate credentials for DEV and PROD. The panel profile includes the web API, job worker, frontend, database and a dedicated Docker API allowlist proxy.

Prepare the backup repository, its password file, the file area and all game data directories first. The panel does not create missing host paths. From infra, check, validate and start in DEV:

    bash ./check-env.sh dev panel backup
    docker compose --env-file .env.dev --profile panel config --quiet
    docker compose --env-file .env.dev --profile panel --profile backup up -d --build
    docker compose --env-file .env.dev --profile panel ps

Do not start the production panel while a data restore is in progress. Existing production database and game data remain separate from application source; use verified backups and a reviewed migration plan. Update and deploy the panel independently from its own repository. See the [service integration guide](../../docs/adding-a-service.md) and [backup module](../backup/README.md).

## Security and backup integration

- Web is unprivileged with a dedicated UID/GID and read-only per-service mounts. The worker has no public port and runs individual jobs with the data owner's UID/GID. Its only elevated capabilities are SETUID, SETGID and KILL. The data root and every selected file must belong to the correct non-root owner; do not use the infrastructure or login account IDs. On Linux, create each game's parent directory with the matching owner, including the parent of split bind mounts. Preserve archive owners until a reviewed migration is performed.
- Mount exactly one data root per managed game at /gameservers/<service>; the panel and Backrest must agree on the path. Set DATA_PATH_ROOTS in web and worker. Web is read-only, worker is read-write, Backrest is read-only. Never mount the entire infrastructure tree, host root, private backups, credentials or other application data.
- The socket proxy loads both files from the reviewed checkout, and scopes all allowed operations to the Compose project. Never set its project to * or use the broad stock proxy switches.
- Set TRUSTED_PROXIES to the unique frontend alias and, if required, the verified exact reverse proxy address. Never trust a game network or a broad CIDR.
- Configure RESTIC_REPO_PATH to the games-only repository, consistent with the backup module's root, and RESTIC_PASSWORD_PATH to a group-readable protected file. The panel mounts the repository read-only except for its locks. Prepare both paths on Linux; Docker Desktop Windows bind mounts do not guarantee Linux ownership. Use independent native Linux volumes for UID-sensitive DEV tests.
- Generate an independent BACKUP_HOOK_TOKEN in the root environment file (at least 32 characters). Only Backrest and the web API consume it; the worker does not need it. Keep the 8081 hook port unpublished. Every hook sends the exact plan ID in X-Hook-Plan and the shared token in X-Hook-Token. A failed start hook, or a response that does not confirm a consistent state, cancels the snapshot.
- Web and worker must use the same BACKUP_LEGACY_SNAPSHOT_IDS; Compose passes it to both. Snapshots without a record stay refused, and Compose deliberately offers no switch to accept them all.
- The panel can stop a server for its backup only after an administrator enables this per service. See [planned stop](../backup/README.md#planned-stop). Update the socket proxy files together with the panel and recreate that container, because the planned stop needs the newer rules.
- Before a production database upgrade: take a logical dump, rotate the JWT secret, review service paths and restore selections, and re-enter RCON credentials afterwards. Verify the application's upgrade and integration documents. Do not copy production data or secrets to DEV.
- Before enabling production routes: verify managed-service discovery, cross-project denial, actual Discord authentication, real save/flush behavior and restores using disposable worlds, worker failure behavior and a restricted user. No automated retention or pruning until independent backups and restores are verified.

## Release and file-area checks

Pin a reviewed source commit before deployment. Label all infrastructure containers as internal; do not approve them as managed game services. Build the web image with the configured panel UID/GID, give the worker only its required capabilities and the shared panel GID, and verify export/cache permissions (2770) and the dedicated web-only files bind (0700). Back up the database and file area together in the private repository.

Server pages are opt-in and need a compatible panel revision. The frontend serves the pages on port 8082 and the route feed for Traefik on port 8083. Never publish the feed port. Set PAGES_ALLOWED_DOMAINS and PAGES_RESERVED_HOSTS to your own values, and reserve every hostname that another service uses. The required Traefik HTTP provider is not configured in this repository; see the [Traefik requirements](../traefik/README.md#server-pages-optional). Rotate the JWT secret before distributing PIN-protected links.
