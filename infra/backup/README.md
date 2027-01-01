# Backup

Restic is the backup engine. Backrest is the private administration interface and scheduler. Both are optional, and starting them does not create repositories, plans, schedules, or retention rules.

## Architecture

    Production host
      Application-consistent data and exports
             -> Backrest (loopback only, one scheduler)
             -> encrypted games repository
             -> encrypted private repository (separate password)
                       |
                       | restic copy, started from the external side
                       v
    Independent external location
      separate encrypted repositories with their own retention

- **Games repository:** game saves and the configuration needed to restore them. The optional panel can read it.
- **Private repository:** databases, application files, certificates, and environment files. The panel must never mount it.
- Store repository passwords offline and separately. Without them the backups cannot be read.
- A repository on the same host does not protect against losing the host.

## Prepare the directories

Backrest does not start if a repository or source directory is missing. An automatically created empty directory would look like a valid path. Create the directories deliberately, from infra; for DEV:

    mkdir -p backup/data/dev/repositories backup/data/dev/private-staging backup/data/dev/secrets
    bash ./check-env.sh dev backup

The preflight lists each remaining game directory. Restore its data, or create the directory empty if you do not use that game. For PROD, BACKUP_REPOSITORY_ROOT defaults to /srv/restic. Restrict the repository, staging, and secret directories to the accounts that need them, and set permissions before initializing a repository.

If the repositories are on a separate disk, use a subdirectory of the mount as BACKUP_REPOSITORY_ROOT. The mount point itself exists even when the disk is not mounted, so the missing-directory check cannot detect that case. The preflight also warns if it finds no initialized games repository.

## Start Backrest

    docker compose --env-file .env.dev --profile backup up -d backrest

The interface binds to loopback only: port 9898 in DEV, 29898 in PROD. Use an SSH tunnel for PROD and do not add a public route. Create the administrator account at first login, before adding repositories. If you provision config.json yourself, include a valid user before you enable authentication; Backrest needs one to start with authentication enabled. That file contains secrets and is ignored by Git.

Backrest has read-only access to the listed game paths and the private staging directory, and write access to the repositories and a separate restore staging directory. It has no Docker socket. An optional one-shot CLI has no network and no access to game paths:

    docker compose --env-file .env.dev run --rm restic-cli version

Repositories appear below /repos and password files below /run/secrets/restic.

## Consistent game backups

[plan.example.json](plan.example.json) is a template for one plan per game server. Scheduling is disabled and all snapshots are kept. Replace the plan ID, container name, and data path with the values from Compose, and review every exclusion for that game.

[render-plan.sh](render-plan.sh) prints the plan for a service of this repository with the correct names, also disabled:

    bash backup/render-plan.sh prod factorio

For 7 Days to Die, the game plan includes the saves directory but excludes serverfiles, lgsm-config, log and backups. Preserve the installation/version provenance and LGSM configuration separately in the protected private backup, and verify a rebuild/restore; the game snapshot is not a complete server installation. Vanilla Plus excludes regenerable BlueMap rendered data and Distant Horizons SQLite caches but retains world and configuration files.

Every plan needs all five hooks. Each calls [panel-hook.sh](panel-hook.sh):

| Backrest condition | Step | Effect |
| --- | --- | --- |
| SNAPSHOT_START | start | Waits for the panel, then asks it to save and hold the server. **Cancels the snapshot** unless the panel explicitly confirms a consistent state. |
| SNAPSHOT_END | end | Releases only its own plan's hold, and starts a server that the panel stopped for this backup. |
| SNAPSHOT_SUCCESS | success | Writes the Backrest success time for the age check, then attempts to confirm the snapshot to the panel. |
| SNAPSHOT_ERROR | failed | Marks the run as failed. |
| SNAPSHOT_WARNING | warning | Marks the run as incomplete. |

With only the start and end hooks, the panel lists new snapshots but refuses to restore or download them. Add the other three before you upgrade the panel. This requires:

- the panel, reachable on the internal hook network;
- the same BACKUP_HOOK_TOKEN for both, set in the root environment file (at least 32 characters);
- the exact plan ID in each hook, and the matching plan assigned to the service in the panel;
- a panel revision with these hooks; see the [verification status](../../docs/verification-status.md).

**Only servers with a verified save hook may be backed up while running.** The Minecraft servers use the save hook of the panel over RCON; confirm it once per server. For every other server, either use the planned stop below or stop it yourself before its backup.

If an end hook is lost, the panel keeps the server stopped or paused, because restic may still be reading. Follow the recovery procedure in the panel's documentation; never put a recovery call into a hook.

## Schedules

Back up each plan manually and restore a sample before scheduling it. Then print the plan with its schedule and enter it in Backrest:

    bash backup/render-plan.sh prod factorio --schedule

| Service | Local time | Server during the backup |
| --- | --- | --- |
| gtnh, atm10, vanillaplus | every three hours, at minute 30, 45 and 10 | runs, saving is paused |
| factorio | daily at 04:00 | stopped by the panel, then started again |
| 7dtd | daily at 04:30 | stopped by the panel, then started again |

The script refuses a schedule without a hook token, and one for 7dtd without proof texts. It cannot see the panel's database, so check the planned stop there yourself. If something is missing, the start hook cancels the snapshot and the server keeps running.

Use Backrest as the only scheduler for these plans. BACKUP_TIMEZONE in the root environment file sets the clock for both Backrest and the panel.

### Planned stop

The planned stop is off by default. It disconnects players without a warning in the game. An administrator enables it per service in the panel:

| Setting | factorio | 7dtd |
| --- | --- | --- |
| Planned stop | Factorio | 7 Days to Die |
| Window | 03:55-04:15 | 04:25-04:45 |
| Overdue after | 26 hours | 26 hours |
| Grace period in Compose | 60 s | 120 s |
| Proof texts | built into the panel | BACKUP_STOP_PROOF_7DTD, blank by default |

The panel allows the snapshot only if the container log proves that the game saved and ended by itself. Check the texts again after every image or game update: a wrong text interrupts play and then refuses the backup.

For 7 Days to Die, these texts were found in an isolated test of the image digest in the environment template:

    BACKUP_STOP_PROOF_7DTD="Executing command 'shutdown' by Telnet|[NET] ServerShutdown|SaveAndCleanupWorld|Persistent GamePrefs saved"

They appear only if the image can shut the game down through Telnet: TelnetEnabled is true, and the port is bound to 127.0.0.1 inside the container. Never publish that port. Before you set the texts, repeat the test with your own image on a disposable world: stop the container with docker stop, compare the log, start it again, and check that the last change is still there. Leave the value blank until then.

No scheduled production run of the two daily plans is recorded yet; see the [verification status](../../docs/verification-status.md). Watch the first run of each.

## Check the age of backups

[check-backups.sh](check-backups.sh) works without the panel and Backrest. It warns on stderr and exits with 1 if a plan has no recent success. The default limit is four hours; append another one to a plan:

    bash backup/check-backups.sh prod gtnh atm10 factorio:26 7dtd:26

It reads the files written by the success hook in Backrest's data directory, which usually needs root. The timestamp records Restic/Backrest success only: the success hook writes it before the panel responds. It is not proof that the panel accepted the snapshot or that it is eligible for restore/download. Check the panel's recorded run and perform a sample restore separately. Nothing installs it. Run it from cron or a systemd timer and make sure that somebody receives the output.

## Snapshots from before the hooks

The panel refuses snapshots that it has no record of. BACKUP_LEGACY_SNAPSHOT_IDS accepts single ones by full ID. Add only snapshots that you restored to a separate directory and loaded in the game. The list belongs in the ignored environment file; the preflight checks its format.

## Private data

Do not back up a live database directory. Write a logical dump and a matching copy of the application files to private-staging, then back up that directory to the private repository. Treat a failed dump as a failed backup. Keep the private plan disabled until database and files are captured consistently together and a restore has been tested.

## Retention and pruning

Keep every snapshot until **both** conditions are met for a repository:

1. An independent external copy has completed and passed restic check.
2. A sample restored from that copy has been verified.

Until then, keep policyKeepAll in every plan and disable the prune schedule in the Backrest settings of each repository. These are separate settings: a plan's retention forgets snapshots, while pruning deletes the unreferenced data. Monitor free space meanwhile.

Afterwards, choose limits that still cover the longest expected gap between external copies. For example, {"policyKeepLastN": 4} on a three-hour schedule covers only about nine hours. The external copy needs its own, longer retention. Never prune and copy at the same time.

## External copy

- Start the copy from the external side with a dedicated SSH key, strict host key checking, and an account restricted to the repository without a shell, Docker, or root access.
- Initialize the external repository with the same chunker parameters: restic init --from-repo ... --copy-chunker-params. Then use restic copy.
- Keep passwords in protected files, not on the command line or in logs.
- If the external system is not always online, copy regularly while it is and alert when the last successful copy becomes too old.

## Restore

1. Restore to the restore staging directory or another host, never directly into a live path.
2. Verify the expected files, version compatibility, ownership, and free space.
3. Stop the service, keep its current data as a rollback copy, and swap the directories on the same filesystem.
4. Start the service and verify it before removing the rollback copy.

Repeat a sample restore regularly and after major updates. Alert on failed backups, outdated external copies, repository errors, and low disk space.

## Panel integration

The panel and Backrest must see the same data at /gameservers/<service>. The panel mounts the games repository read-only, with write access only to its locks directory. Players use the panel and never receive access to Backrest, a repository, or its password. See the [panel module](../smithers-panel/README.md).

## References

- [Restic: working with repositories](https://restic.readthedocs.io/en/stable/045_working_with_repos.html)
- [Backrest](https://github.com/garethgeorge/backrest) and its [1.15.1 configuration schema](https://github.com/garethgeorge/backrest/blob/v1.15.1/proto/v1/config.proto)
