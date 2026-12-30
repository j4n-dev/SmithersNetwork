# Security and production operations

## Local configuration

Store all real domains and credentials exclusively in ignored .env files. Examples:
- Root: DASHBOARD_HOST, BESZEL_HOST, BESZEL_APP_URL.
- services: service-specific hostnames and application/database credentials.
- smithers-panel: PANEL_HOST and DISCORD_REDIRECT_URI (must match the OAuth application exactly); keep private source-repository credentials outside the infrastructure repository.
- traefik: ACME email and a DNS API token with the minimum required permissions.

PROD web routes are disabled initially. Enable only deliberately configured routes. Docker API socket proxies, RCON, and databases must not be publicly accessible. A public GitHub repository does not authorize exposing production services.

## Before deployment

- Keep the host up to date, verify SSH keys and firewall rules, minimize root access, and restrict Docker permissions.
- Verify firewall behavior including Docker port publishing; published ports can bypass host firewall rules.
- Configure and test TLS, DNS, and authentication per environment. Do not reuse self-signed DEV certificates as the PROD configuration.
- Use separate DB, JWT, RCON, and OAuth secrets. During migration, account for encryption keys protecting existing database contents.
- Update service and image versions in a controlled manner, review current dependency advisories, and pin release images by digest where possible.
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

The panel backend's Docker access is restricted but is not equivalent to a complete sandbox. Panel backup and restore have not been tested end to end with every real game save. The DEV base stack, static Compose models, and basic local smoke tests do not establish production readiness. A thorough dependency and runtime security review remains necessary before exposing services publicly.
