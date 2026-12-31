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

The start hook calls [panel-hook.sh](panel-hook.sh), which asks the panel to save and hold the server. It cancels the snapshot unless the panel explicitly confirms a consistent state. The end hook releases only its own plan's hold. This requires:

- the panel, reachable on the internal hook network;
- the same BACKUP_HOOK_TOKEN for both, set in the root environment file (at least 32 characters);
- the exact plan ID in each hook, and the matching plan assigned to the service in the panel.

**Only servers with a verified save hook may be backed up while running.** Stop every other game server yourself before its backup. The hooks never stop a server, and no schedule should assume that they do.

Back up each plan manually and restore a sample before scheduling it. Then use a three-hour schedule and offset the minutes so that plans sharing a repository do not start together:

    {"cron": "0 */3 * * *", "clock": "CLOCK_LOCAL"}
    {"cron": "20 */3 * * *", "clock": "CLOCK_LOCAL"}

Use Backrest as the only scheduler for these plans.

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
