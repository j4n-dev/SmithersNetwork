# Security

## Reporting a vulnerability

Do not publish vulnerability details, credentials, or private deployment information in an issue, pull request, or discussion.

1. Open this repository's **Security** tab on GitHub. If **Report a vulnerability** is offered, use it to send a private advisory. See [GitHub's instructions](https://docs.github.com/en/code-security/security-advisories/guidance-on-reporting-and-writing-information-about-vulnerabilities/privately-reporting-a-security-vulnerability).
2. If that option is not available, open an issue that only asks the maintainer for a private contact channel. Leave out all technical details.

Include the affected file and commit, the impact, and steps to reproduce with placeholder values. Report problems in Traefik, Restic, Backrest, Beszel, a container image, or a game server to that project, unless the configuration in this repository causes them.

Only the current main branch is maintained. There is no guaranteed response time.

## Local configuration

Store all real domains and credentials exclusively in ignored .env files. Examples:
- Root: DASHBOARD_HOST, BESZEL_HOST, BESZEL_APP_URL.
- services: service-specific hostnames and application/database credentials.
- smithers-panel: PANEL_HOST and DISCORD_REDIRECT_URI (must match the OAuth application exactly); keep source-repository credentials outside the infrastructure repository.
- traefik: ACME email and a DNS API token with the minimum required permissions.

New PROD environments bind to loopback, with web routes disabled. Enable only deliberately configured routes. Docker API socket proxies, RCON, databases, and backup administration must not be publicly accessible.

## Before deployment

- Keep the host up to date, verify SSH keys and firewall rules, minimize root access, and restrict Docker permissions.
- Verify firewall behavior including Docker port publishing; published ports can bypass host firewall rules.
- Run infra/check-env.sh for the profiles you intend to start. It names missing settings without printing values. Compose validation alone accepts blank secrets.
- Configure and test TLS, DNS, and authentication per environment. Do not reuse self-signed DEV certificates as the PROD configuration.
- Use separate DB, JWT, RCON, and OAuth secrets. During migration, account for encryption keys protecting existing database contents.
- Update service and image versions in a controlled manner, review current dependency advisories, and pin release images by digest where possible. See [image pinning](infra/README.md#image-versions-and-pinning).
- Container scope filters and isolated networks reduce risk but do not provide true tenant isolation on a shared Docker daemon. Run untrusted test workloads on a separate host or VM.
- Back up all data externally before migration, generate checksums, and test restoration in an isolated environment. Prefer logical database backups and restores.
- Enable large game servers individually, verify versions and world formats against existing data, and test resource limits.
- Test panel OAuth, the Beszel agent, in-game connections, and restore functions before production use.

## Git verification before pushing

    git status --short
    git diff --cached --stat
    git ls-files
    git check-ignore -v infra/.env.prod infra/games/data/prod/save.tar _archive/local-backup.tar

Never force-add production files with git add -f. Secrets must not exist in Git history either. If credentials are accidentally published, revoke or rotate them immediately; merely deleting the file is insufficient.

## Known limitations

- The panel backend's Docker access is restricted but is not equivalent to a complete sandbox. The panel also shares an internal control network with the Minecraft servers, so its hook endpoint relies on its token.
- Panel backup and restore have not been verified end to end with every supported game. See the [verification status](docs/verification-status.md).
- The backup hook token can stop and start game servers for which an administrator enabled the planned stop. Keep the hook network limited to the panel and Backrest.
- The optional health report for the status page runs as root on the host, because it reads container states from Docker.
- The status page image contains one unmaintained, unused Go package; see its [known remainder](infra/services/status-page/README.md#known-remainder).
- Several image tags are mutable, and mods downloaded at startup are not verified by checksum.
- Static Compose validation and basic local smoke tests do not establish production readiness. Perform a dependency and runtime security review before exposing services publicly.
