#!/bin/sh
# Fail closed when the server cannot confirm a consistent state.
set -eu
[ "$#" -eq 3 ] || { echo "Usage: panel-hook.sh start|end|success|failed|warning CONTAINER PLAN" >&2; exit 2; }
step=$1
container=$2
plan=$3
case "$step" in start|end|success|failed|warning) ;; *) exit 2 ;; esac
for value in "$container" "$plan"; do
    case "$value" in ""|.|..|*[!A-Za-z0-9_.-]*) echo "Invalid hook identifier" >&2; exit 2 ;; esac
done
: "${PANEL_HOOK_TOKEN:?Missing panel hook token}"
panel="http://backend:8081/internal"
if [ "$step" = success ]; then
    # Written before the panel is asked: check-backups.sh reads its age on the host, whatever state the panel is in.
    heartbeat=${BACKUP_HEARTBEAT_DIR:-/data/heartbeat}
    { mkdir -p "$heartbeat" && date -u +%s > "$heartbeat/$plan"; } || echo "The heartbeat could not be written" >&2
fi
# A planned stop answers only once the server has stopped, which can take its whole grace period.
call_hook() {
    curl -fsS -m 600 -X POST -H "X-Hook-Token: $PANEL_HOOK_TOKEN" -H "X-Hook-Plan: $plan" "$panel/backup-hook/$container/$1"
}
# The panel may still be starting after a reboot or an upgrade: wait, by default about three minutes.
# 404 means a panel without this endpoint; its hook still decides.
wait_for_panel() {
    attempts=${PANEL_READY_ATTEMPTS:-36}
    while :; do
        code=$(curl -s -o /dev/null -w '%{http_code}' -m 10 "$panel/ready") || code=000
        case "$code" in 200|404) return 0 ;; esac
        attempts=$((attempts - 1))
        [ "$attempts" -gt 0 ] || return 1
        sleep "${PANEL_READY_DELAY:-5}"
    done
}
# Accept only a JSON object whose own "consistent" value is true. Any other value for that key,
# at any depth, rejects the response. The image has no JSON parser, so ambiguity means "no".
is_consistent() {
    body=$(printf '%s' "$1" | tr -d '\r\n\t' | sed 's/^ *//')
    case "$body" in "{"*) ;; *) return 1 ;; esac
    values=$(printf '%s\n' "$body" | grep -Eo '"consistent" *: *[^],} ]*') || return 1
    if printf '%s\n' "$values" | grep -Evq ': *true$'; then return 1; fi
    # Collapse nested objects, then require the key in the outer one.
    printf '%s\n' "$body" | sed -e ':a' -e 's/\(.\){[^{}]*}/\1null/' -e 'ta' | grep -Eq '"consistent" *: *true *[,}]'
}
if [ "$step" != start ]; then
    # Try even if the panel does not report ready: a lost end hook leaves a stopped server waiting.
    wait_for_panel || true
    call_hook "$step" >/dev/null
    exit
fi
if ! wait_for_panel; then
    echo "Snapshot canceled: the panel is not ready" >&2
    exit 1
fi
if response=$(call_hook start) && is_consistent "$response"; then
    echo "Consistent snapshot authorized"
    exit 0
fi
# Releasing only this plan cannot lift another plan's hold; the watchdog covers a lost connection.
call_hook end >/dev/null || true
echo "Snapshot canceled: the service did not confirm a consistent state" >&2
exit 1
