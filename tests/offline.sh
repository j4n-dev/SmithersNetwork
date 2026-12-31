#!/usr/bin/env bash
# Offline checks: no containers, no network and no access to local environment files.
# Works on a temporary copy of the public files. Compose checks are skipped if Docker is absent.
set -uo pipefail
root=$(cd "$(dirname "$0")/.." && pwd) || exit 2
temp_root=$(cd "${TMPDIR:-/tmp}" && pwd -P) || exit 2
work=$(mktemp -d "$temp_root/smithers-offline.XXXXXXXX") || exit 2
work=$(cd "$work" && pwd -P) || exit 2
case "$work" in "$temp_root"/smithers-offline.*) ;; *) exit 2 ;; esac
cleanup() {
  local resolved
  [[ -d "$work" && ! -L "$work" ]] || return 0
  resolved=$(cd "$work" && pwd -P) || return 1
  [[ "$resolved" == "$work" && "${resolved%/*}" == "$temp_root" ]] || return 1
  rm -rf -- "$resolved"
}
trap cleanup EXIT

failures=0
ok() { printf 'ok    %s\n' "$1"; }
bad() { printf 'FAIL  %s\n' "$1"; failures=$((failures + 1)); }
expect() { # DESCRIPTION EXPECTED ACTUAL
  if [[ "$2" == "$3" ]]; then ok "$1"; else bad "$1 (expected $2, got $3)"; fi
}

# Tracked and new public files only; ignored env files and data are never copied.
git -C "$root" ls-files -coz --exclude-standard -- infra ansible |
  tar -C "$root" --null -T - -cf - | tar -C "$work" -xf - || exit 2
cd "$work/infra" || exit 2
unset ENVIRONMENT COMPOSE_PROJECT_NAME COMPOSE_PROFILES

echo '# Script syntax'
for file in init-env.sh check-env.sh backup/panel-hook.sh ../ansible/motd/0*; do
  bash -n "$file"; expect "syntax: ${file##*/}" 0 $?
done

echo '# Backup hook with a stub HTTP client'
mkdir "$work/stub"
cat > "$work/stub/curl" <<'STUB'
#!/bin/sh
for last in "$@"; do :; done
printf '%s\n' "${last##*/}" >> "$STUB_CALLS"
[ "$STUB_RC" -eq 0 ] || exit "$STUB_RC"
printf '%s' "$STUB_BODY"
STUB
chmod +x "$work/stub/curl"
hook() { # DESCRIPTION EXPECTED_RC EXPECTED_CALLS HTTP_RC BODY
  : > "$work/calls"
  PATH="$work/stub:$PATH" STUB_CALLS="$work/calls" STUB_RC="$4" STUB_BODY="$5" PANEL_HOOK_TOKEN=stub \
    sh backup/panel-hook.sh start container plan > /dev/null 2>&1
  local rc=$?
  expect "hook: $1" "$2 $3" "$rc $(tr '\n' ' ' < "$work/calls" | sed 's/ $//')"
}
hook 'consistent response is accepted' 0 'start' 0 '{"consistent": true}'
hook 'additional fields are accepted' 0 'start' 0 '{"plan":"a","consistent":true,"hold":{"minutes":5}}'
hook 'multi-line JSON is accepted' 0 'start' 0 $'{\n  "consistent" : true\n}\n'
hook 'false is rejected and released' 1 'start end' 0 '{"consistent":false}'
hook 'nested true with outer false is rejected' 1 'start end' 0 '{"consistent":false,"previous":{"consistent":true}}'
hook 'nested true alone is rejected' 1 'start end' 0 '{"previous":{"consistent":true}}'
hook 'nested false is rejected' 1 'start end' 0 '{"consistent":true,"previous":{"consistent":false}}'
hook 'string value is rejected' 1 'start end' 0 '{"consistent":"true"}'
hook 'longer literal is rejected' 1 'start end' 0 '{"consistent":trueish}'
hook 'array is rejected' 1 'start end' 0 '[{"consistent":true}]'
hook 'quoted text is rejected' 1 'start end' 0 '{"message":"\"consistent\":true"}'
hook 'empty response is rejected' 1 'start end' 0 ''
hook 'HTTP failure is rejected' 1 'start end' 22 ''
(unset PANEL_HOOK_TOKEN; sh backup/panel-hook.sh start container plan > /dev/null 2>&1)
[[ $? -ne 0 ]]; expect 'hook: missing token is rejected' 0 $?
PANEL_HOOK_TOKEN=stub sh backup/panel-hook.sh start '../container' plan > /dev/null 2>&1
expect 'hook: invalid identifier is rejected' 2 $?

echo '# Environment initialization'
for env in dev prod; do
  bash ./init-env.sh "$env" > /dev/null; expect "init: $env" 0 $?
done
grep -Eq '^COUCHDB_PASSWORD=[0-9a-f]{64}$' services/.env.dev; expect 'init: DEV secret generated' 0 $?
grep -Eq '^COUCHDB_PASSWORD=$' services/.env.prod; expect 'init: PROD secret stays blank' 0 $?
grep -Eq '^MINECRAFT_EULA=$' minecraft/.env.dev; expect 'init: EULA is not accepted' 0 $?
echo '# marker' >> services/.env.dev
bash ./init-env.sh dev > /dev/null
tail -n 1 services/.env.dev | grep -q marker; expect 'init: existing file is kept' 0 $?

echo '# Preflight'
bash ./check-env.sh > /dev/null 2>&1; expect 'preflight: environment is required' 2 $?
bash ./check-env.sh dev nonsense > /dev/null 2>&1; expect 'preflight: unknown profile' 2 $?
for env in dev prod; do
  bash ./check-env.sh "$env" > /dev/null; expect "preflight: fresh $env base stack passes" 0 $?
done
for profile in gtnh atm10 panel backup backup-cli beszel-agent; do
  bash ./check-env.sh prod "$profile" > /dev/null; expect "preflight: unconfigured prod $profile fails" 1 $?
done
output=$(bash ./check-env.sh prod gtnh 2>&1)
grep -q MINECRAFT_EULA <<< "$output"; expect 'preflight: names the EULA key' 0 $?
sed -i 's/^MINECRAFT_EULA=$/MINECRAFT_EULA=TRUE/' minecraft/.env.prod
bash ./check-env.sh prod gtnh > /dev/null; expect 'preflight: accepted EULA passes' 0 $?
sed -i 's/^BESZEL_ROUTE_ENABLED=false/BESZEL_ROUTE_ENABLED=true/' .env.prod
output=$(bash ./check-env.sh prod 2>&1)
grep -q 'BESZEL_HOST.*example domain' <<< "$output"; expect 'preflight: example route host' 0 $?
sed -i 's/^BESZEL_ROUTE_ENABLED=true/BESZEL_ROUTE_ENABLED=false/' .env.prod
sed -i 's/^COUCHDB_PASSWORD=$/COUCHDB_PASSWORD=canary-value/' services/.env.prod
sed -i 's/^JWT_SECRET=$/JWT_SECRET=canary-value/' smithers-panel/.env.prod
output=$(bash ./check-env.sh prod all 2>&1)
[[ "$output" == *JWT_SECRET* && "$output" != *canary-value* ]]
expect 'preflight: values are never printed' 0 $?

echo '# Compose model (client-side only)'
if docker compose version > /dev/null 2>&1; then
  export DOCKER_HOST=tcp://127.0.0.1:1
  model() { docker compose --env-file ".env.$1" "${@:2}" config --format json 2> /dev/null; }
  for env in dev prod; do
    docker compose --env-file ".env.$env" --profile '*' config --quiet; expect "compose: $env is valid" 0 $?
    services=$(docker compose --env-file ".env.$env" config --services | sort | tr '\n' ' ')
    expect "compose: $env default services" \
      'app-proxy beszel obsidian-livesync traefik-socket-proxy ' "$services"
  done
  expect 'compose: fresh PROD publishes on loopback only' 0 "$(model prod --profile '*' | grep -c '"host_ip": "0.0.0.0"')"
  model prod | grep -Eq '"replicas": 0'; expect 'compose: optional database is off in fresh PROD' 0 $?
  model dev | grep -Eq '"replicas": 1'; expect 'compose: optional database is on in DEV' 0 $?
  model dev --profile gtnh | grep -Eq '"EULA": ""'; expect 'compose: blank EULA is passed as blank' 0 $?

  # An env file from an earlier version must keep its previous behavior.
  sed -i '/^OBSIDIAN_REPLICAS=/d' services/.env.prod
  sed -i -e '/^MINECRAFT_EULA=/d' -e '/_ENABLE_WHITELIST=/d' minecraft/.env.prod
  sed -i '/^RESTIC_REPO_PATH=/d' smithers-panel/.env.prod
  docker compose --env-file .env.prod config --quiet; expect 'upgrade: base stack stays valid' 0 $?
  model prod | grep -Eq '"replicas": 1'; expect 'upgrade: database keeps running' 0 $?
  model prod --profile gtnh | grep -Eq '"EULA": "TRUE"'; expect 'upgrade: earlier EULA acceptance is kept' 0 $?
else
  echo 'skip  Docker Compose is not available'
fi

echo '# Ignore rules'
cd "$root" || exit 2
for path in infra/.env.prod infra/backup/data/prod/secrets/games-password infra/backup/config.json \
            infra/backup/plan.live.json infra/smithers-panel/any-checkout/file infra/runner/.credentials \
            infra/docker-compose.override.yml ansible/inventory.prod.yml ansible/vars.prod.yml \
            id_ed25519 private-notes.md infra/private-notes.md export.sql.zst .claude/settings.local.json; do
  git -c core.excludesFile= check-ignore -q --no-index "$path"; expect "ignored: $path" 0 $?
done
expect 'no tracked file is ignored' '' "$(git ls-files -ci --exclude-standard)"

echo
if ((failures > 0)); then
  printf '%d check(s) failed.\n' "$failures"
  exit 1
fi
echo 'All executed checks passed.'
