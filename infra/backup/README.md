# Backup and maintenance: target architecture

**Decision:** Restic is the backup engine and Backrest is the private administration interface on the VPS. Implementation follows host reinstallation and successful PROD restoration. No timers or production backup jobs are enabled yet. Existing migration TAR archives remain untouched.

## Architecture

    Linux/PROD
      Application-consistent data and configuration
      systemd service + timer (or Backrest scheduling: one scheduler only)
             -> encrypted local Restic repository (short history)
             -> Backrest web interface, admin access only
                 ^
                 | SFTP over SSH, connection initiated by Windows
                 |
    Windows home workstation (not always online)
      Task Scheduler: after login/startup and regularly while online
      restic copy -> separate encrypted repository (longer history)
      optional Backrest -> local web interface for external copies

No SSH port is exposed on the home workstation. No new NAS or cloud storage is required. Linux file names and metadata remain within the Restic repository; do not extract individual world files to NTFS.

## Data selection and consistency

- Minecraft servers and modpacks: worlds, player saves, dimensions, mods, and configuration actually required for restoration; use a save/flush hook or a brief scheduled shutdown to back up running worlds consistently. Do not exclude Minecraft region files.
- Non-Minecraft game servers: game saves and required configuration; create a consistent game save before backup.
- General application databases and synchronization services: consistent backup of data and configuration, initially using a brief scheduled shutdown or tested replication/export strategy.
- Panel and other relational databases: logical database dump, application and user configuration; a dump failure aborts the backup.
- Traefik: persistent ACME file (0600), configuration, and required PROD environment files/secrets. Store them in an encrypted backup repository, not Git.
- Beszel: persistent hub data and configuration including authentication; use a consistent backup (do not copy an active SQLite file without coordination).
- Exclude regenerable BlueMap web maps, Distant Horizons LOD data, logs, and download/build caches only after service-specific verification. No blanket deletion patterns or recursive Docker volume pruning.

## Workflow

1. Server: install Restic from a trusted source and use a dedicated encrypted repository. Back up private services daily and game servers every three hours via Backrest hooks after a successful integration test. Use Persistent=true for the timer, a lock to prevent overlapping runs, and monitor recoverability and free capacity.
2. External copy: a Windows scheduled task starts after login or on a regular schedule while the workstation is on; retry later if the connection is unavailable. No parallel copy jobs. Use a dedicated SSH key (strict host key checking) and an SFTP account restricted to the Restic repository, without shell, Docker, or root access. Restic may require repository locks depending on copy mode: grant write access only where technically necessary, not for backup payload or deletion. Pruning and copying must not run concurrently.
3. Initialize the separate external repository with identical chunker parameters (restic init --from-repo ... --copy-chunker-params). Copy snapshots using restic copy --from-repo ... --from-password-file ...; passwords are stored in separate ACL/file-permission-protected files, not Git, logs, or command lines. After a successful copy, check snapshots and repository integrity; log the result and timestamp locally.
4. Backrest runs on the server in a private admin area only (VPN/SSH tunnel or an explicitly secured reverse proxy). Optionally run it locally on the workstation on loopback (9898) for external repositories. Import the Restic repository to view snapshots, initiate restores, and review status and checks. Use only one scheduler per backup, with no competing automated pruning. Do not grant friends access to Backrest or the Restic repository.
5. Periodically test a sample restore into a separate destination, monthly or after a major modpack/database update. Keep Restic passwords securely offline and separately. Do not rely on a permanently attached external filesystem for the only copy.

## Preliminary retention and alerts

- Server: game servers every three hours, keeping at most four successful snapshots per service/plan (approximately nine hours of history during continuous operation). Private services remain daily. Do not enable automatic pruning until external copy and restoration have been tested successfully.
- Local: seven daily, four weekly, and three monthly snapshots if capacity permits. Use independent retention, not deletion tied to the server's policy.
- Alert on backup failures, last successful external copy older than 72 hours, repository errors, and low disk space (>80% used). Deliver warnings outside the server host or review them on the next startup. While the workstation is offline, the local server backup is the only temporary protection; a server failure can destroy data created since the last external copy.

## Operations and maintenance

- Daily (automatic): security updates (Ansible already prepared), private backups, certificate renewal (Traefik), and Beszel resource monitoring. Game server backups every three hours.
- Weekly: check backup status, storage, image updates, and pending reboots.
- Monthly: test in DEV before updating PROD images, perform a sample restore, and selectively clean up caches and images.
- Quarterly: review SSH keys, firewall rules, and service permissions; remove unnecessary services from the active stack.

## References

- [Restic: copying snapshots between repositories](https://restic.readthedocs.io/en/stable/045_working_with_repos.html)
- [Backrest](https://github.com/garethgeorge/backrest)
- [Ubuntu: security updates](https://documentation.ubuntu.com/security/security-updates/)

## Self-service for friends (architecture proposal)

The existing Smithers Panel is more than a ZIP manager: the reviewed original code includes Discord OAuth, approval of new users, roles and service assignments, audit logging, container control, logs, RCON, and a ZIP world restore with progress reporting. The existing restore function stops the container, renames the world, extracts the archive, and restarts the server. It lacks a complete rollback guarantee on failure. Downloads are not implemented in the reviewed backup API; loading a backup in the existing implementation primarily means restoring a game save on the server.

Proposal: retain the panel for explicitly authorized players and move the backup engine to Restic snapshots; keep Backrest for administrators. Friends must not have access to global repositories, secrets, arbitrary file paths, or the Backrest admin API. Approve users by stable Discord ID and grant per-game-server permissions; separate permissions for viewing, downloading, restoring, starting/stopping, and administration. Expose a public HTTPS site only for restricted portal operations; friends do not require general VPN/SSH access. Secure the administrative area separately.

Perform restores server-side using an authorized snapshot ID and exactly the permitted service: lock per game server, restore to staging, verify world structure, free capacity, and ownership requirements; stop in a controlled manner, back up the current world, perform an atomic swap on the same filesystem, and verify startup. If an error occurs before a successful commit, restore the previous world and verify its state. Track progress as a persistent job independent of browser disconnection. No shell access or arbitrary paths. If downloads are needed, provide short-lived, authorized exports of assigned worlds only, with size and concurrency limits and auditing; never automatically publish configuration or database backups.

## Panel integration contract (2026-12-29)

The separate panel project is developing a Restic/Backrest integration. Application source is not part of this repository; review the approved private checkout, final revision, and tests before adapting its infrastructure integration. Do not build a duplicate backup engine.

- Games: dedicated encrypted repository at /srv/restic/games; private services use a technically separate repository that the panel never mounts. Keep distinct passwords securely offline. Mount the games repository read-only in the panel, with write access only to its locks directory; do not expose additional general host mounts.
- Service assignment uses a stable Backrest plan ID (tag plan:<Plan-ID>) and a verified snapshot path. Backrest and the panel must see the same absolute game server data paths. For each managed world, verify the actual world paths and additional world metadata.
- Backrest exclusively via loopback/SSH tunnel; no public Traefik router. Hooks use an internal network and a dedicated token, with no Docker socket exposure to Backrest. Test hook completion, failure paths, and locks before activation.
- Game server backups are scheduled every three hours with a maximum of four snapshots per plan on the VPS. External copies have their own longer retention policy. Private services are backed up daily initially. No automatic deletion until the first external copy and restore are verified.
- Backrest is the only game server scheduler after the hook integration is ready and tested. Until then, no automated live game server backup without verified application consistency. Create separate consistent private DB/file backups; no parallel jobs against the same repository.
- Synchronize to the home workstation only after configuring a dedicated restricted SFTP identity and testing host-key verification. No secrets or real repository configuration in Git.

## Compose module

The central infra/docker-compose.yml includes this module with its environment-specific .env files. Copy .env.dev.example and .env.prod.example to the matching local .env files if missing. PROD repository root is /srv/restic; DEV uses separate local data directories. Create and protect the root and service source directories on the target first; if a live source is missing, Backrest deliberately fails to start instead of creating an empty substitute. No passwords in examples or Git.

From infra, start the admin UI explicitly:

    docker compose --env-file .env.dev --profile backup up -d backrest

Default loopback ports: DEV 9898, PROD 29898. For PROD use an SSH tunnel to localhost:29898. Authentication must be configured at first login. The UI is not a public Traefik router. The Backrest image is pinned to the panel team's selected 1.15.1 digest and includes Restic. It has read-only mounts for exactly the selected game paths, a read-only private staging mount (populate with consistent DB/application exports, not a live database), writable repositories and a separate restore staging directory. Never restore directly into a live service path. No Docker socket or panel hook network yet.

Optional one-shot CLI, with no network or access to live game paths:

    docker compose --env-file .env.dev run --rm restic-cli version

For local repositories use /repos/games or /repos/private and separate password files in data/<environment>/secrets, mounted read-only at /run/secrets/restic. Set Linux directory/file permissions before initialising. Backrest must use the matching encrypted repository password; its local config contains secrets and is ignored by Git. No plans, timers, pruning or restore hooks are activated by this scaffold. When the panel branch is ready, add the dedicated internal hook network and tested per-service plans. Games: every 3 hours, keep last 4 per plan on VPS, first verify external copy and restore before enabling deletion. Private data stay in a separate repository. Do not copy the panel's example retention unchanged.

### Validation (2026-12-29)

Initial DEV/TEST/PROD central Compose config --quiet with both backup profiles passed; neither service starts without an explicit profile. Isolated smoke project under _archive: Restic 0.20.0 initialised two separate encrypted repositories; synthetic file backup and verified restore matched SHA-256, Backrest HTTP 200 on loopback; test containers stopped and test network removed. No production data was mounted, no schedule or retention enabled. Real Backrest plans, repository credentials, panel's hooks and Windows external-copy task remain to configure and test after server restore.

**Environment change (2026-12-29):** TEST retired. DEV and PROD remain. Existing TEST configuration privately archived; no TEST data removed.
