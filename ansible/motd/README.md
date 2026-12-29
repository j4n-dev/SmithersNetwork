# Smithers Message of the Day

These three Bash scripts provide the optional SSH login dashboard used on Ubuntu: hostname, uptime, random Smithers quotes, load per core, RAM/disk usage, IP addresses, container status, security update timer, pending updates and certificate lifetimes. No actual addresses, certificates, credentials or backups are stored here.

Install after host hardening, from this directory on the Linux host:

    sudo install -o root -g root -m 0755 00-smithers 01-smithers-maintenance 02-smithers-tls /etc/update-motd.d/
    sudo run-parts /etc/update-motd.d

If the standard Ubuntu banners duplicate these sections, selectively disable their executable bit (for example 00-header, 10-help-text, 50-landscape-sysinfo, 50-motd-news, 90-updates-available and 91-contract-ua-esm-status). Keep their files for rollback and do not disable security updates themselves. The custom maintenance section uses the existing update-notifier cache; unknown or stale data is reported. Restore executable bits if desired.

TLS reads certificate expiry from the protected ACME file; it never prints key material. No Docker group membership is needed for the login user where Ubuntu PAM generates the dashboard as root. The status shows unavailable if permissions or dependencies prevent a check. Restic snapshot status is planned after real backup jobs are configured; no fake status is shown.

The scripts are intentionally separate from mandatory Ansible hardening. They do not start services or change firewall settings.
