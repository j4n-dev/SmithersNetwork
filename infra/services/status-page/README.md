# Status page

Optional public status page based on [Gatus](https://github.com/TwiN/gatus) (profile: status). It shows names, groups, results and times, nothing else. It has no Docker socket, no published port, and no credentials for other services.

A status page on the same host disappears together with the host. Use an external monitor to detect a complete outage.

## Set up

From infra, for PROD (use dev accordingly):

1. Copy services/status-page/config.example.yaml to config.prod.yaml in the same directory. Git ignores the copy. Keep only the services you run and use your own public addresses.
2. Replace each token placeholder with its own value from openssl rand -hex 32, or remove external-endpoints if you do not use the health reports.
3. Create services/data/prod/status-page. On Linux, UID 65532 must own it (mode 0700) and must be able to read the configuration, for example with group 65532 and mode 0640.
4. Check, build and start:

       bash ./check-env.sh prod status
       docker compose --env-file .env.prod --profile status up -d --build status-page

5. Set STATUS_PAGE_HOST and, once DNS and TLS are ready, STATUS_PAGE_ROUTE_ENABLED=true. If you use server pages in the panel, add the host name to PAGES_RESERVED_HOSTS first.

The public route accepts only GET and HEAD. The API that receives results needs POST and a token, and is reachable only inside the Docker network.

## What to check

- Check web applications through their public address. A service that requires a login is reachable when it answers 401.
- Entries in the group "Reported game status" show Online or Offline instead of Healthy or Unhealthy.
- Do not check a game behind Traefik by TCP. The proxy accepts the connection even if the game is down. Report the container's health instead.
- Never add administration interfaces, databases, or RCON as public checks. Their state can be reported as a boolean, as below.

## Health reports

[health/send.py](health/send.py) runs on the host every minute and reports true or false for

- a container of this Compose project that has a health check ("service"), or
- an HTTP service on 127.0.0.1 that answers 200 ("url"), such as the Backrest interface.

Anything it cannot confirm is reported as unhealthy. If the reports stop, Gatus marks the entries as unhealthy after the heartbeat interval. A healthy Backrest interface does not mean that backups succeed; use [check-backups.sh](../../backup/README.md#check-the-age-of-backups) for that.

Each key is the group and the name of the entry in lowercase, with spaces replaced by hyphens and joined by an underscore: infrastructure_backrest-interface.

Installation needs root and is not automated. From services/status-page/health, after copying settings.example.json to settings.json and filling in the same tokens as in the page configuration:

    sudo install -d -m 0700 /etc/smithers-status-health
    sudo install -m 0600 settings.json /etc/smithers-status-health/settings.json
    sudo install -m 0600 send.py /etc/smithers-status-health/send.py
    sudo install -m 0644 smithers-status-health.service smithers-status-health.timer /etc/systemd/system/
    sudo systemctl daemon-reload
    sudo systemctl enable --now smithers-status-health.timer

Then delete the local settings.json. The script runs as root because reading container states needs the Docker socket; review it before installing.

## Origin of the image

There is no prebuilt image to trust: [Dockerfile](Dockerfile) builds it from public sources.

| Input | Pinned by |
| --- | --- |
| Gatus 5.38.0 source | commit d255d0cd4d69ce818574cfdb3a7e82407e6559d7 |
| Go 1.27.5 and Node 22 | image digests in the Dockerfile |
| Go modules | [patches/dependencies.patch](patches/dependencies.patch) (go.mod, go.sum) and go mod verify |
| Frontend packages | the same patch (package.json, package-lock.json) and npm ci without install scripts |
| Online/Offline label | [patches/game-status-label.patch](patches/game-status-label.patch), three Vue files |
| All patched files | [patched.sha256](patched.sha256) |

The official 5.38.0 image had High findings in Go modules, and the unchanged lockfile had High findings in frontend packages, when this was prepared on 1 January 2027. The patch raises only the affected packages and what they require.

The amd64 build is reproducible and fails if the binary does not have the recorded SHA-256. The CA certificates come from the pinned Go image.

**This is not an official Gatus build.** Gatus and the patches to it are licensed under the [Apache License 2.0](LICENSE). The unmodified upstream license is included here and in the built image. The patch files record changes to upstream dependency manifests/lockfiles and Vue components; see [THIRD-PARTY.md](THIRD-PARTY.md) for provenance. The rest of this infrastructure repository remains MIT-licensed. Return to the official image once a release contains the fixes.

### Known remainder

Scanners report GO-2026-5932: golang.org/x/crypto/openpgp is unmaintained and has no fixed version. Gatus uses it only through its GitHub alerting provider, which is not configured here. Assess it before you enable that provider.

### Updating

1. Change the commit, regenerate both patches against it, and update patched.sha256.
2. Build, scan the image, and check the page with synthetic services.
3. Record the new binary checksum in the Dockerfile.
