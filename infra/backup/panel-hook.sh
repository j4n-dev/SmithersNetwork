#!/bin/sh
# Fail closed when the server cannot confirm a consistent save.
set -eu
[ "$#" -eq 3 ] || { echo "Usage: panel-hook.sh start|end CONTAINER PLAN" >&2; exit 2; }
step=$1
container=$2
plan=$3
case "$step" in start|end) ;; *) exit 2 ;; esac
for value in "$container" "$plan"; do
    case "$value" in ""|*[!A-Za-z0-9_.-]*) echo "Invalid hook identifier" >&2; exit 2 ;; esac
done
: "${PANEL_HOOK_TOKEN:?Missing panel hook token}"
call_hook() {
    curl -fsS -m 120 -X POST -H "X-Hook-Token: $PANEL_HOOK_TOKEN" -H "X-Hook-Plan: $plan" "http://backend:8081/internal/backup-hook/$container/$1"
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
if [ "$step" = end ]; then
    call_hook end >/dev/null
    exit
fi
if response=$(call_hook start) && is_consistent "$response"; then
    echo "Consistent snapshot authorized"
    exit 0
fi
# Releasing only this plan cannot lift another plan's hold; the watchdog covers a lost connection.
call_hook end >/dev/null || true
echo "Snapshot canceled: the service did not confirm a consistent state" >&2
exit 1
