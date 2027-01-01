#!/usr/bin/env bash
# Warn when a plan has not reported a successful snapshot recently enough. Needs neither the panel nor Backrest.
# The success hook (panel-hook.sh) writes the time of each success to Backrest's data folder. Read-only.
# Exit codes: 0 all plans are recent, 1 at least one is not, 2 wrong usage.
set -uo pipefail
usage() {
  echo "Usage: bash check-backups.sh dev|prod PLAN[:MAX_AGE_HOURS] ... (default: 4 hours)" >&2
  exit 2
}
case "${1:-}" in dev|prod) env_name=$1; shift ;; *) usage ;; esac
(($# > 0)) || usage
directory=${BACKUP_HEARTBEAT_DIR:-$(cd "$(dirname "$0")" && pwd)/data/$env_name/backrest/state/heartbeat}
for entry in "$@"; do
  [[ "$entry" =~ ^[A-Za-z0-9_-][A-Za-z0-9_.-]*(:[1-9][0-9]{0,3})?$ ]] || usage
done

now=$(date -u +%s)
problems=0
problem() { printf 'BACKUP WARNING  %s: %s\n' "$1" "$2" >&2; problems=$((problems + 1)); }
for entry in "$@"; do
  plan=${entry%%:*}
  hours=4
  [[ "$entry" == *:* ]] && hours=${entry##*:}
  if [[ ! -f "$directory/$plan" ]]; then
    problem "$plan" "no successful snapshot has been reported"
    continue
  fi
  last=$(head -c 32 "$directory/$plan" 2> /dev/null | tr -d '\r\n')
  if [[ ! "$last" =~ ^[1-9][0-9]{9}$ ]]; then
    problem "$plan" "the recorded time cannot be read"
  elif ((last > now + 300)); then
    problem "$plan" "the recorded time is in the future; check the clock"
  elif ((now - last > hours * 3600)); then
    problem "$plan" "last success $(((now - last) / 3600)) hours ago, limit $hours"
  fi
done
((problems == 0))
