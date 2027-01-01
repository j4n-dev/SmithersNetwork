#!/usr/bin/env bash
# Print one reviewed Backrest plan for a game service. Changes nothing and never prints configured values.
# The schedule stays disabled unless --schedule is given and the local settings it depends on are present.
set -euo pipefail
cd "$(dirname "$0")"
usage() { echo "Usage: bash render-plan.sh dev|prod gtnh|atm10|vanillaplus|factorio|7dtd [--schedule]" >&2; exit 2; }
(($# == 2 || $# == 3)) || usage
env_name=$1
service=$2
case "$env_name" in dev|prod) ;; *) usage ;; esac
[[ $# -eq 2 || "$3" == --schedule ]] || usage

# Offset within the hour: plans share one repository. The daily plans stop their server, so each has its own slot
# and the panel needs a window around it (see README.md).
extra_excludes=()
log_dir=logs
case "$service" in
  gtnh) cron='30 */3 * * *' ;;
  atm10) cron='45 */3 * * *' ;;
  vanillaplus)
    cron='10 */3 * * *'
    # Regenerable: rendered map tiles and level-of-detail caches.
    extra_excludes=("/gameservers/$service/bluemap" "/gameservers/$service/**/DistantHorizons.sqlite*") ;;
  factorio) cron='0 4 * * *' ;;
  7dtd)
    cron='30 4 * * *'
    log_dir=log
    # Saves remain included; server installation and LGSM configuration have separate protection.
    extra_excludes=("/gameservers/$service/serverfiles" "/gameservers/$service/lgsm-config") ;;
  *) usage ;;
esac

# Last assignment, without quotes and line end; the value is only tested, never printed.
setting() { [[ ! -f "$1" ]] || sed -n "s/^$2=//p" "$1" | tail -n 1 | tr -d "\r\"'"; }
schedule='"disabled": true'
if [[ "${3:-}" == --schedule ]]; then
  token=$(setting "../.env.$env_name" BACKUP_HOOK_TOKEN)
  if ((${#token} < 32)); then
    echo "Refused: BACKUP_HOOK_TOKEN is missing or shorter than 32 characters; every snapshot would be canceled." >&2
    exit 1
  fi
  if [[ "$service" == 7dtd && -z "$(setting "../smithers-panel/.env.$env_name" BACKUP_STOP_PROOF_7DTD)" ]]; then
    echo "Refused: BACKUP_STOP_PROOF_7DTD is blank, so the panel cannot prove a graceful stop. See README.md." >&2
    exit 1
  fi
  schedule="\"cron\": \"$cron\", \"clock\": \"CLOCK_LOCAL\""
fi

hook() { # CONDITION ON_ERROR STEP SEPARATOR
  printf '    {"conditions": ["CONDITION_SNAPSHOT_%s"], "onError": "%s",\n' "$1" "$2"
  printf '     "actionCommand": {"command": "sh /hooks/panel-hook.sh %s smithers-%s-%s-1 %s"}}%s\n' \
    "$3" "$env_name" "$service" "$service" "$4"
}
printf '{\n  "id": "%s",\n  "repo": "games",\n  "paths": ["/gameservers/%s"],\n  "excludes": [\n' "$service" "$service"
for path in "/gameservers/$service/backups" "/gameservers/$service/$log_dir" ${extra_excludes[@]+"${extra_excludes[@]}"}; do
  printf '    "%s",\n' "$path"
done
printf '    ".panel-staging-*",\n    ".panel-previous"\n  ],\n'
printf '  "schedule": {%s},\n  "retention": {"policyKeepAll": true},\n  "hooks": [\n' "$schedule"
hook START ON_ERROR_CANCEL start ,
hook END ON_ERROR_IGNORE end ,
hook SUCCESS ON_ERROR_IGNORE success ,
hook ERROR ON_ERROR_IGNORE failed ,
hook WARNING ON_ERROR_IGNORE warning ''
printf '  ]\n}\n'
