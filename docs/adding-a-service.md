# Adding or changing a service

This guide is the reusable workflow for humans and coding agents. It applies to future services regardless of the current service inventory. Source definitions and environment examples are authoritative; do not duplicate changing versions, game names, and port inventories in general READMEs.

## 1. Research and design

Before editing, identify:

- The official service/server documentation and trusted maintained container image or verified Dockerfile. Confirm supported architecture, software version, dependencies, license, and any game/server EULA requirements.
- The desired mode: non-Minecraft game server, Minecraft server/modpack, general application, infrastructure component, or separately maintained application.
- Exact TCP/UDP protocol and port requirements, whether a web UI exists, whether clients require direct publishing, and whether the protocol supports a reverse proxy. Do not infer this from another game's configuration.
- Persistent data, world/save paths, config, database and cache paths, service UID/GID, required disk space, expected CPU/RAM, and graceful shutdown/save procedure. Determine which content is regenerable versus irreplaceable.
- Access requirements, authentication, admin/control interfaces, and the desired DEV/PROD exposure. Determine whether the owner actually wants panel management and self-service restore.
- A rollback plan: exact previous version, verified backup, configuration, permissions, and recovery steps. For a new service, use fresh DEV data.

Present the integration plan and call out missing information or changes to public exposure before proceeding. Do not deploy the proposed service just because its configuration has been added.

## 2. Choose the module and files

| Service type | Primary files |
| --- | --- |
| Non-Minecraft game | infra/games/docker-compose.yml and its .env.dev.example / .env.prod.example |
| Minecraft or modpack | infra/minecraft/docker-compose.yml and its .env.dev.example / .env.prod.example |
| General application/support service | infra/services/docker-compose.yml and its .env.dev.example / .env.prod.example |
| Shared infrastructure | infra/docker-compose.yml and root .env.dev.example / .env.prod.example; use a dedicated included module if appropriate |
| Backup integration | infra/backup/docker-compose.yml and backup documentation |
| Separate application | Its own repository; keep only the integration Compose/configuration in SmithersNetwork |

Work from the central infra directory. Keep Compose include paths and their module-specific environment files. Do not turn modules into independently deployed Compose projects.

When adding a new module rather than a service to an existing module, add its include to infra/docker-compose.yml and update both environment initialization scripts (Initialize-Env.ps1 and init-env.sh). Add its required settings to check-env.sh. Validate both environments. Do not introduce a third TEST environment.

## 3. Compose and environment contract

- Select a stable, lowercase, unique service key. For optional services (especially games), use a matching profile. Related dependencies must be available under the same profile or a compatible dependency model. Test that the default stack does not unexpectedly start optional services. Do not add a profile to a service that existing deployments start by default, because a normal up would then skip it. Use a replica setting that defaults to 1 when the key is missing.
- Use an explicit upstream image version or trusted immutable digest where possible. Pin game/modpack versions independently when a container image tag does not also pin installed game files. Do not silently upgrade existing worlds.
- Set restart policy, graceful stop timeout, health checks where supported, bounded logging, and resource limits where appropriate. Account for other services and host headroom. Avoid privileged mode, host networking, and broad capabilities unless the verified requirement justifies them.
- Use only the logical networks needed. Keep data paths relative to their included module, typically ./data/${ENVIRONMENT}/<service>/... . Do not reuse another service's mounts or hardcode Windows/production absolute paths. Named volumes must be project-scoped and documented.
- Respect the upstream container's actual UID/GID and permissions. Do not apply a blanket recursive chown. Use read-only mounts where appropriate; prevent accidental creation of empty restore sources when reading existing data.
- Reference service-specific configuration through the module's two local environment files. Put shared host bindings and published port variables in both root environment templates, since the central proxy and modules need them. New defaults must not override existing local settings: existing environment files are never rewritten, so a missing new key must keep the earlier behavior. Do not use ${KEY:?...} for optional modules, because Compose also resolves it while their profile is off. Add required values to check-env.sh instead.
- Use .env.dev.example and .env.prod.example for public templates. Both bind to loopback by default, and DEV uses fresh data. PROD examples use safe placeholder hosts and empty credentials, with public web routes disabled until deliberately activated. Leave license or EULA acceptance blank so that each user decides. Never copy real values into templates.
- Do not make the entire project dependent on source code from a separate repository being available. Keep separately maintained components opt-in when an external source checkout is required.

## 4. Network and Traefik decision

Inspect the verified service protocol first. Traefik is the central proxy, not a requirement to route every packet through HTTP.

| Exposure | Configuration |
| --- | --- |
| Private service or DB | No published ports or public Traefik router. Use only internal service networks. |
| HTTP/HTTPS web application | Connect to app-proxy. Use an HTTP router on websecure, a hostname from the module env file, a backend service port, explicit Docker network label, and authentication where appropriate. |
| Raw TCP game protocol through Traefik | Connect to games-proxy or minecraft-proxy as appropriate. Define a dedicated TCP entrypoint and host port in the root Compose. Use TCP router/service labels and the correct backend port. For non-TLS traffic, HostSNI wildcard requires a dedicated port; hostname routing is not generally available for arbitrary plaintext TCP. |
| UDP game protocol through Traefik | Connect to the appropriate game proxy network. Define a dedicated UDP entrypoint and publish the host port with /udp; configure UDP router/service and backend port. UDP has no HTTP host routing. |
| Protocol requiring direct connections or multiple adjacent ports | Publish only required host ports with explicit /tcp or /udp and HOST_BIND, and use an isolated service network. Do not publish the same host port on Traefik as well. |

The project currently uses these shared logical networks, whose names are scoped by the environment:

- app-proxy -> smithers-${ENVIRONMENT}-web
- games-proxy -> smithers-${ENVIRONMENT}-games
- minecraft-proxy -> smithers-${ENVIRONMENT}-minecraft
- minecraft-control -> separate internal control network; join only if panel management genuinely requires it.

Traefik discovers containers through its scoped, internal Docker API proxy. It uses exposedByDefault=false and a project-label constraint. New containers must opt in explicitly. Always set traefik.docker.network to the correct environment-specific network when multiple networks are attached. A matching Compose network declaration in more than one include must agree with the central definition. Never create an unrelated duplicate network with the same logical name.

### Illustrative routing templates

These are examples, not deployable definitions or numbers. Replace placeholders with verified service-specific values. For HTTP, the router stays disabled in PROD examples until explicitly enabled.

    labels:
      traefik.enable: "${NEW_SERVICE_ROUTE_ENABLED:-false}"
      traefik.docker.network: smithers-${ENVIRONMENT}-web
      traefik.http.routers.new-service.rule: "Host(`${NEW_SERVICE_HOST}`)"
      traefik.http.routers.new-service.entrypoints: websecure
      traefik.http.services.new-service.loadbalancer.server.port: "<verified-container-port>"

For a raw TCP/UDP service, select a unique root entrypoint and a unique root environment host-port variable. Define the entrypoint on app-proxy and add the correct protocol to its root port mapping. A service profile only prevents the game service from starting; a proxy entrypoint can still listen while that profile is inactive. Keep the provider firewall closed until commissioning.

For example, after replacing the port placeholders, add one of these alternatives to the existing app-proxy environment and ports in infra/docker-compose.yml. Use distinct entrypoint names if both protocols are required. TCP and UDP can share the same numeric host port if the service requires it and neither protocol conflicts with an existing binding; never create a second app-proxy service:

    # TCP alternative: root app-proxy service
    environment:
      TRAEFIK_ENTRYPOINTS_NEWGAME_ADDRESS: ":<verified-entrypoint-port>"
    ports:
      - "${HOST_BIND}:${NEW_GAME_PORT}:<verified-entrypoint-port>/tcp"

    # UDP alternative: root app-proxy service
    environment:
      TRAEFIK_ENTRYPOINTS_NEWGAME_ADDRESS: ":<verified-entrypoint-port>/udp"
    ports:
      - "${HOST_BIND}:${NEW_GAME_PORT}:<verified-entrypoint-port>/udp"

Define NEW_GAME_PORT in both root .env examples with a verified, non-conflicting host port. The Traefik entrypoint port is internal to the proxy container and can differ from the backend service container port; the router's load balancer label must use the backend's real listening port. For HTTP applications, reuse the existing websecure entrypoint rather than reserving another public port.

    # TCP example, on the game service:
    labels:
      traefik.enable: "true"
      traefik.docker.network: smithers-${ENVIRONMENT}-games
      traefik.tcp.routers.new-game.entrypoints: newgame
      traefik.tcp.routers.new-game.rule: "HostSNI(`*`)"
      traefik.tcp.routers.new-game.service: new-game
      traefik.tcp.services.new-game.loadbalancer.server.port: "<verified-container-port>"

    # UDP example, on the game service:
    labels:
      traefik.enable: "true"
      traefik.docker.network: smithers-${ENVIRONMENT}-games
      traefik.udp.routers.new-game.entrypoints: newgame
      traefik.udp.routers.new-game.service: new-game
      traefik.udp.services.new-game.loadbalancer.server.port: "<verified-container-port>"

For a service using direct publishing, use "${HOST_BIND}:${NEW_GAME_PORT}:<verified-container-port>/<protocol>" in its module port mapping instead of the corresponding proxy entrypoint. Verify every required port individually; do not expose an entire range without a documented reason.

### DNS, TLS, firewall

- Check the exact network and port map against existing Compose definitions to avoid conflicts. Check both DEV and PROD, including host services and the provider filter. An IPv4 wildcard binding does not by itself establish IPv6 reachability.
- For web routes, use the existing websecure entrypoint and PROD ACME/Cloudflare DNS-01 setup. DEV does not have a publicly trusted certificate by default. Keep the actual domain and DNS token in ignored local environment files. Confirm DNS and TLS only when authorized.
- Raw game protocols may require DNS-only records and dedicated ports rather than a standard HTTP CDN proxy. Verify the current DNS/proxy provider capabilities and game client requirements from official documentation. Do not assume HTTP proxying also supports arbitrary TCP/UDP.
- UFW alone is not sufficient for published Docker ports. Before activating a public service, explicitly review both provider/upstream firewall rules and host Docker-aware filtering for IPv4 and IPv6. Keep administrative, database, Docker API, monitoring administration, Restic, and RCON ports private. Changes to live firewall or DNS require explicit authorization.
- Record intended public protocol/port combinations in the deployment plan, not a hardcoded inventory in a general README. Where appropriate, update the local Ansible approved public_service_ports only after approval. Keep the public template restrictive.

## 5. Backup, monitoring, and panel access

- Identify all irreplaceable state and a consistent backup method. If running game data needs a flush or stop, verify how to save, wait for the save to complete, and resume the server safely. Do not assume a crash-consistent copy is valid.
- Add a narrowly scoped read-only source mount to Backrest when needed; avoid a broad directory mount. For private services use a consistent export/dump in private staging. Game data belongs to the games repository; private app/DB/config secrets belong to a separate encrypted repository.
- Reuse the game's per-service backup plan and stable plan ID/tag if applicable. Offset the schedules of plans that share a repository, and use one scheduler. Keep all snapshots, with pruning disabled, until an independent external copy and a sample restore from it have been verified. For servers without a verified save hook, use a tested planned stop or stop them manually before a backup. Add the service to render-plan.sh with its own time slot. See [backup documentation](../infra/backup/README.md).
- Plan a restore path that never writes to the only live copy: staged restore, validation, service lock, controlled shutdown, rollback, and verified restart. For game servers, verify expected world/save files and compatible versions.
- Beszel already monitors Docker containers; confirm metrics visibility without exposing sockets or admin ports. Use service health checks where supported and document actionable failure indicators.
- If the owner wants the service managed by the panel, consider the smithers.managed label and its actual discovery/scope filtering. Do not assume the label alone grants permissions. Use explicit service-level RBAC, per-operation permissions, restricted mount paths, and audit records. Never give the panel access to private backups or other unrelated files. Review the separately maintained panel repository and coordinate with its owner before changing its application code or API contract.

## 6. Documentation and validation

Update relevant module guidance only when its general responsibilities or workflow change. Keep general READMEs service-agnostic: the actual definitions, .env examples, and service-specific configuration files are the live inventory. Record upstream references, version/compatibility, required ports, data paths, resource requirements, save/restore procedure, and verification results alongside the relevant configuration or in a dedicated service-specific change record when needed.

From infra, use the existing validation script on Windows or run the following for each environment:

    docker compose --env-file .env.dev --profile "*" config --quiet
    docker compose --env-file .env.prod --profile "*" config --quiet
    docker compose --env-file .env.dev --profile "*" config --services
    docker compose --env-file .env.dev --profile "*" config --profiles

Compose validation accepts blank secrets, so also run bash ./check-env.sh for the environment and profile. Run bash tests/offline.sh from the repository root after changing scripts, templates, Compose files, or ignore rules, and extend it for new behavior.

Do not print full resolved Compose config containing secrets. Validate defaults and ensure only expected services are selected; check route/port collisions and mount paths. Test only the new service and its required dependencies with disposable DEV data. Replace new-service with the actual Compose key:

    docker compose --env-file .env.dev up -d new-service
    docker compose --env-file .env.dev ps new-service
    docker compose --env-file .env.dev logs --tail 50 new-service
    docker compose --env-file .env.dev stop new-service

Where relevant, verify client connections with the correct protocol, health, save/flush, restart, persistence, backup and staged restore, resource usage and permissions. Use an isolated test project for destructive or integration tests; do not stop unrelated DEV sessions. Test an Ansible syntax check when actual host provisioning changes. If a check cannot be performed, report that rather than claiming success.

## 7. Deployment handoff and completion checklist

Before commissioning, confirm with the owner:
- Reviewed service version, resource budget and authentication.
- Both environments validated; DEV smoke test and relevant restore test passed.
- Required local PROD environment values and directories/UID/GID are in place, with verified backups and rollback.
- Approved public protocol/port pairs, provider/host firewall, actual DNS and TLS, if relevant.
- Optional backup plans and panel permissions reviewed; no duplicate schedulers or automatic destructive retention.
- No active production restore; no unrelated service restart.

Deploy only after authorization, from the central Compose project using the infra account and exactly the required service(s) or profile. Verify health, connectivity, logs, metrics and backup behavior before announcing production readiness. Keep the previous version and backup until recovery is proven. Report the changed files, validation results, prerequisites and remaining checks. Keep secrets and private deployment records out of Git.
