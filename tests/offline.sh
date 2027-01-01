#!/usr/bin/env bash
# Offline checks: no containers, no network and no access to local environment files.
# Pipes end in "has" instead of grep -q, which would stop early and fail the producer under pipefail.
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
has() { grep -E -- "$1" > /dev/null; }
ok() { printf 'ok    %s\n' "$1"; }
bad() { printf 'FAIL  %s\n' "$1"; failures=$((failures + 1)); }
expect() { # DESCRIPTION EXPECTED ACTUAL
  if [[ "$2" == "$3" ]]; then ok "$1"; else bad "$1 (expected $2, got $3)"; fi
}

# Tracked and new public files only; ignored env files and data are never copied.
git -C "$root" ls-files -coz --exclude-standard -- infra ansible tests |
  tar -C "$root" --null -T - -cf - | tar -C "$work" -xf - || exit 2
cd "$work/infra" || exit 2
unset ENVIRONMENT COMPOSE_PROJECT_NAME COMPOSE_PROFILES

echo '# Script syntax'
for file in init-env.sh check-env.sh backup/*.sh ../ansible/motd/0*; do
  bash -n "$file"; expect "syntax: ${file##*/}" 0 $?
done

echo '# Backup hook with a stub HTTP client'
mkdir "$work/stub"
cat > "$work/stub/curl" <<'STUB'
#!/bin/sh
for last in "$@"; do :; done
case "$last" in */ready) printf '%s' "${STUB_READY:-200}"; exit 0 ;; esac
case "$*" in *"X-Hook-Plan: plan "*) ;; *) exit 99 ;; esac
printf '%s\n' "${last##*/}" >> "$STUB_CALLS"
[ "$STUB_RC" -eq 0 ] || exit "$STUB_RC"
printf '%s' "$STUB_BODY"
STUB
chmod +x "$work/stub/curl"
hook() { # DESCRIPTION EXPECTED_RC EXPECTED_CALLS HTTP_RC BODY
  : > "$work/calls"
  PATH="$work/stub:$PATH" STUB_CALLS="$work/calls" STUB_RC="$4" STUB_BODY="$5" PANEL_HOOK_TOKEN=stub \
    PANEL_READY_ATTEMPTS=2 PANEL_READY_DELAY=0 BACKUP_HEARTBEAT_DIR="$work/heartbeat" \
    sh backup/panel-hook.sh "${step:-start}" container plan > /dev/null 2>&1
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
STUB_READY=404 hook 'a panel without the ready endpoint still decides' 0 'start' 0 '{"consistent":true}'
STUB_READY=503 hook 'a panel that is not ready cancels without a call' 1 '' 0 '{"consistent":true}'
for step in end success failed warning; do
  hook "$step is reported once" 0 "$step" 0 ''
done
step=end STUB_READY=503 hook 'end is sent even if the panel is not ready' 0 'end' 0 ''
step=end hook 'a lost end is an error' 22 'end' 22 ''
step=recover hook 'recover is never a hook' 2 '' 0 ''
grep -Eq '^[0-9]{10}$' "$work/heartbeat/plan"; expect 'hook: success writes the heartbeat' 0 $?
rm -f "$work/heartbeat/plan"
step=failed hook 'failure is reported' 0 'failed' 0 ''
[[ ! -e "$work/heartbeat/plan" ]]; expect 'hook: failure writes no heartbeat' 0 $?
step=success hook 'an unreachable panel does not hide the success' 22 'success' 22 ''
[[ -e "$work/heartbeat/plan" ]]; expect 'hook: heartbeat does not depend on the panel' 0 $?
(unset PANEL_HOOK_TOKEN; sh backup/panel-hook.sh start container plan > /dev/null 2>&1)
[[ $? -ne 0 ]]; expect 'hook: missing token is rejected' 0 $?
PANEL_HOOK_TOKEN=stub sh backup/panel-hook.sh start '../container' plan > /dev/null 2>&1
expect 'hook: invalid identifier is rejected' 2 $?
PANEL_HOOK_TOKEN=stub sh backup/panel-hook.sh success container .. > /dev/null 2>&1
expect 'hook: parent directory is not a plan' 2 $?

echo '# Backup age check'
age() { # DESCRIPTION EXPECTED_RC ARGUMENTS...
  BACKUP_HEARTBEAT_DIR="$work/ages" bash backup/check-backups.sh "${@:3}" > /dev/null 2>&1; expect "age: $1" "$2" $?
}
mkdir "$work/ages"
now=$(date -u +%s)
echo "$((now - 3 * 3600))" > "$work/ages/recent"
echo "$((now - 25 * 3600))" > "$work/ages/daily"
echo "$((now + 7200))" > "$work/ages/future"
echo 'not a time' > "$work/ages/broken"
age 'recent plan passes' 0 prod recent
age 'daily plan passes with its own limit' 0 prod recent daily:26
age 'overdue plan fails' 1 prod recent daily
age 'plan without a success fails' 1 prod recent never
age 'future time fails' 1 prod future
age 'unreadable time fails' 1 prod broken
age 'path is rejected' 2 prod ../recent
age 'plans are required' 2 prod

echo '# Environment initialization'
for env in dev prod; do
  bash ./init-env.sh "$env" > /dev/null; expect "init: $env" 0 $?
done
grep -Eq '^COUCHDB_PASSWORD=[0-9a-f]{64}$' services/.env.dev; expect 'init: DEV secret generated' 0 $?
grep -Eq '^COUCHDB_PASSWORD=$' services/.env.prod; expect 'init: PROD secret stays blank' 0 $?
grep -Eq '^MINECRAFT_EULA=$' minecraft/.env.dev; expect 'init: EULA is not accepted' 0 $?
echo '# marker' >> services/.env.dev
bash ./init-env.sh dev > /dev/null
tail -n 1 services/.env.dev | has marker; expect 'init: existing file is kept' 0 $?

grep -Eq '^VANILLAPLUS_RCON_PASSWORD=[0-9a-f]{64}$' minecraft/.env.dev; expect 'init: new DEV RCON secret generated' 0 $?

echo '# Backup plans'
plan() { bash backup/render-plan.sh "$@" 2> /dev/null; }
for service in gtnh atm10 vanillaplus factorio 7dtd; do
  output=$(plan prod "$service")
  steps=$(grep -o 'panel-hook.sh [a-z]*' <<< "$output" | cut -d' ' -f2 | tr '\n' ' ')
  expect "plan: $service has the five hooks" 'start end success failed warning ' "$steps"
  expect "plan: $service hooks name its container and plan" 5 "$(grep -c " smithers-prod-$service-1 $service\"" <<< "$output")"
  expect "plan: $service cancels on a failed start only" 1 "$(grep -c ON_ERROR_CANCEL <<< "$output")"
  grep -q '"disabled": true' <<< "$output" && grep -q policyKeepAll <<< "$output" && ! grep -q cron <<< "$output"
  expect "plan: $service is disabled and keeps everything" 0 $?
  grep -q "target: /gameservers/$service$" backup/docker-compose.yml; expect "plan: $service path is mounted" 0 $?
done
# 7DTD has a singular log directory, and only its saves belong to this game snapshot.
output=$(plan prod 7dtd)
for path in backups log serverfiles lgsm-config; do
  grep -Fq "\"/gameservers/7dtd/$path\"" <<< "$output"; expect "plan: 7DTD excludes $path" 0 $?
done
! grep -Eq '"/gameservers/7dtd/(saves|logs)(/|")' <<< "$output"
expect 'plan: 7DTD preserves saves and does not invent a logs exclusion' 0 $?
output=$(plan prod vanillaplus)
for path in '/gameservers/vanillaplus/bluemap' '/gameservers/vanillaplus/**/DistantHorizons.sqlite*'; do
  grep -Fq "\"$path\"" <<< "$output"; expect "plan: Vanilla Plus excludes $path" 0 $?
done
! grep -Eq '"/gameservers/vanillaplus/(world|config)(/|")' <<< "$output"
expect 'plan: Vanilla Plus retains world and configuration' 0 $?
expect 'plan: template has the five hooks' 'start end success failed warning ' \
  "$(grep -o 'panel-hook.sh [a-z]*' backup/plan.example.json | cut -d' ' -f2 | tr '\n' ' ')"
plan prod factorio --schedule > /dev/null; expect 'plan: no schedule without a hook token' 1 $?
sed -i 's/^BACKUP_HOOK_TOKEN=$/BACKUP_HOOK_TOKEN=canary-canary-canary-canary-canary/' .env.prod
plan prod factorio --schedule | has '"cron": "0 4 \* \* \*", "clock": "CLOCK_LOCAL"'
expect 'plan: Factorio daily at 04:00' 0 $?
plan prod 7dtd --schedule > /dev/null; expect 'plan: no 7DTD schedule without a proof' 1 $?
sed -i "s/^BACKUP_STOP_PROOF_7DTD=$/BACKUP_STOP_PROOF_7DTD='synthetic [x] marker|second'/" smithers-panel/.env.prod
plan prod 7dtd --schedule | has '"cron": "30 4 \* \* \*", "clock": "CLOCK_LOCAL"'
expect 'plan: 7DTD daily at 04:30' 0 $?
expect 'plan: no two schedules share a slot' '' "$(for s in gtnh atm10 vanillaplus factorio 7dtd; do
  plan prod "$s" --schedule | grep -o '"cron": "[^"]*"'; done | sort | uniq -d)"
bash backup/render-plan.sh prod 7dtd --schedule 2>&1 | has 'canary|synthetic'; expect 'plan: values are never printed' 1 $?
sed -i 's/^BACKUP_HOOK_TOKEN=.*/BACKUP_HOOK_TOKEN=/' .env.prod
sed -i 's/^BACKUP_STOP_PROOF_7DTD=.*/BACKUP_STOP_PROOF_7DTD=/' smithers-panel/.env.prod
if command -v node > /dev/null; then
  for service in gtnh vanillaplus 7dtd; do
    plan dev "$service" | node -e 'JSON.parse(require("fs").readFileSync(0))' 2> /dev/null
    expect "plan: $service is valid JSON" 0 $?
  done
else
  echo 'skip  node is not available for the JSON check'
fi

echo '# Status page'
if python3 -I -c '' > /dev/null 2>&1; then
  python3 ../tests/test_status_health.py > /dev/null 2>&1; expect 'status: health report unit tests' 0 $?
else
  echo 'skip  python3 is not available: run tests/test_status_health.py separately'
fi

echo '# Preflight'
bash ./check-env.sh > /dev/null 2>&1; expect 'preflight: environment is required' 2 $?
bash ./check-env.sh dev nonsense > /dev/null 2>&1; expect 'preflight: unknown profile' 2 $?
for env in dev prod; do
  bash ./check-env.sh "$env" > /dev/null; expect "preflight: fresh $env base stack passes" 0 $?
done
for profile in gtnh atm10 vanillaplus status panel backup backup-cli beszel-agent; do
  bash ./check-env.sh prod "$profile" > /dev/null; expect "preflight: unconfigured prod $profile fails" 1 $?
done
output=$(bash ./check-env.sh prod gtnh 2>&1)
grep -q MINECRAFT_EULA <<< "$output"; expect 'preflight: names the EULA key' 0 $?
sed -i 's/^MINECRAFT_EULA=$/MINECRAFT_EULA=TRUE/' minecraft/.env.prod
bash ./check-env.sh prod gtnh > /dev/null; expect 'preflight: accepted EULA passes' 0 $?
bash ./check-env.sh prod vanillaplus > /dev/null; expect 'preflight: accepted EULA passes for Vanilla Plus' 0 $?
mkdir -p services/data/prod/status-page
sed 's/REPLACE_WITH_TOKEN_./synthetic/' services/status-page/config.example.yaml > services/status-page/config.prod.yaml
bash ./check-env.sh prod status > /dev/null; expect 'preflight: example domain in the status page fails' 1 $?
sed -i 's/example\.com/example.net/' services/status-page/config.prod.yaml
bash ./check-env.sh prod status > /dev/null; expect 'preflight: configured status page passes' 0 $?
cp services/status-page/config.example.yaml services/status-page/config.dev.yaml
output=$(bash ./check-env.sh dev status 2>&1)
grep -q 'token is still the placeholder' <<< "$output"; expect 'preflight: placeholder token fails' 0 $?

panel_finding() { # DESCRIPTION EXPECTED_MATCHES KEY VALUE TEXT
  sed -i "s#^$3=.*#$3=$4#" smithers-panel/.env.prod
  expect "preflight: $1" "$2" "$(bash ./check-env.sh prod panel 2>&1 | grep -c "$5")"
}
id_a=$(printf 'a%.0s' {1..64})
id_b=$(printf 'b%.0s' {1..64})
legacy=BACKUP_LEGACY_SNAPSHOT_IDS
panel_finding 'legacy list may be blank' 0 $legacy '' $legacy
panel_finding 'valid legacy list passes' 0 $legacy "plan:one=$id_a,plan:two=$id_b" $legacy
panel_finding 'short legacy ID fails' 1 $legacy "plan:one=${id_a:1}" $legacy
panel_finding 'trailing comma fails' 1 $legacy "plan:one=$id_a," $legacy
panel_finding 'repeated legacy ID fails' 1 $legacy "plan:one=$id_a,plan:two=$id_a" $legacy
sed -i "s/^$legacy=.*/$legacy=/" smithers-panel/.env.prod
mkdir smithers-panel/source
git -C smithers-panel/source init -q
git -C smithers-panel/source -c user.name=test -c user.email=test@example.com commit -q --allow-empty -m test
revision=$(git -C smithers-panel/source rev-parse HEAD)
pin=PANEL_SOURCE_REVISION
panel_finding 'unpinned panel source warns' 1 $pin '' "$pin is blank"
panel_finding 'pinned panel source passes' 0 $pin "$revision" $pin
panel_finding 'branch name is not a pin' 1 $pin main 'must be a full commit ID'
panel_finding 'other panel commit fails' 1 $pin "${id_a:0:40}" "commit is not $pin"
touch smithers-panel/source/change
panel_finding 'changed panel checkout fails' 1 $pin "$revision" 'has local changes'
rm -rf smithers-panel/source/.git
panel_finding 'panel source without Git fails' 1 $pin "$revision" 'no Git checkout'
rm -rf smithers-panel/source
sed -i "s/^$pin=.*/$pin=/" smithers-panel/.env.prod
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
  model prod | has '"replicas": 0'; expect 'compose: optional database is off in fresh PROD' 0 $?
  model dev | has '"replicas": 1'; expect 'compose: optional database is on in DEV' 0 $?
  model dev --profile gtnh | has '"EULA": ""'; expect 'compose: blank EULA is passed as blank' 0 $?

  expect 'compose: new public routes are off' 0 \
    "$(model prod --profile status --profile vanillaplus | grep -c '"traefik.enable": "true"')"
  output=$(model prod --profile vanillaplus)
  expect 'compose: map port is published on loopback only' 1 \
    "$(grep -A1 '"host_ip": "127.0.0.1"' <<< "$output" | grep -c '"target": 8100')"
  grep -Eq '"target": 25575' <<< "$output"; expect 'compose: RCON is not published' 1 $?
  sed -i 's/^HOST_BIND=.*/HOST_BIND=0.0.0.0/' .env.prod
  model prod --profile vanillaplus | grep -A1 '"host_ip": "0.0.0.0"' | has '"target": 8100'
  expect 'compose: public HOST_BIND does not publish the map port' 1 $?
  sed -i 's/^HOST_BIND=.*/HOST_BIND=127.0.0.1/' .env.prod
  for service in status-page vanillaplus-map; do
    model prod --profile '*' | has "routers\.$service\.rule.*\) .u0026.u0026 \(Method\(\`GET\`\) \|\| Method\(\`HEAD\`\)\)\""
    expect "compose: $service route is read-only" 0 $?
  done
  output=$(docker compose --env-file .env.prod --profile status config status-page 2> /dev/null)
  grep -q 'read_only: true' <<< "$output" && grep -q 'user: 65532:65532' <<< "$output" &&
    ! grep -Eq 'docker.sock|ports:|cap_add' <<< "$output"
  expect 'compose: status page is isolated' 0 $?
  expect 'compose: unrecorded snapshots are refused by web and worker' 2 \
    "$(model prod --profile panel | grep -c '"BACKUP_ACCEPT_UNRECORDED_SNAPSHOTS": "false"')"
  sed -i 's/^BACKUP_TIMEZONE=.*/BACKUP_TIMEZONE=UTC/' .env.prod
  expect 'compose: Backrest and panel share one time zone' 2 \
    "$(model prod --profile panel --profile backup | grep -Ec '"(TZ|BACKUP_WINDOW_TIMEZONE)": "UTC"')"

  # An env file from an earlier version must keep its previous behavior.
  sed -i '/^OBSIDIAN_REPLICAS=/d' services/.env.prod
  sed -i -e '/^MINECRAFT_EULA=/d' -e '/_ENABLE_WHITELIST=/d' minecraft/.env.prod
  sed -i -e '/^RESTIC_REPO_PATH=/d' -e '/^BACKUP_/d' -e '/^PANEL_SOURCE_REVISION=/d' smithers-panel/.env.prod
  sed -i '/^BACKUP_TIMEZONE=/d' .env.prod
  sed -i '/^STATUS_PAGE_/d' services/.env.prod
  sed -i '/^VANILLAPLUS_/d' minecraft/.env.prod
  docker compose --env-file .env.prod --profile '*' config --quiet; expect 'upgrade: all profiles stay valid' 0 $?
  expect 'upgrade: missing keys add no warnings' '' "$(docker compose --env-file .env.prod --profile '*' config --quiet 2>&1)"
  model prod --profile vanillaplus | has '"EULA": ""'; expect 'upgrade: no EULA is assumed for the new server' 0 $?
  bash ./check-env.sh prod vanillaplus > /dev/null; expect 'upgrade: preflight asks for the EULA' 1 $?
  docker compose --env-file .env.prod config --quiet; expect 'upgrade: base stack stays valid' 0 $?
  model prod | has '"replicas": 1'; expect 'upgrade: database keeps running' 0 $?
  model prod --profile gtnh | has '"EULA": "TRUE"'; expect 'upgrade: earlier EULA acceptance is kept' 0 $?
else
  echo 'skip  Docker Compose is not available'
fi

echo '# Ignore rules'
cd "$root" || exit 2
for path in infra/.env.prod infra/backup/data/prod/secrets/games-password infra/backup/config.json \
            infra/backup/plan.live.json infra/smithers-panel/any-checkout/file infra/runner/.credentials \
            infra/services/status-page/config.prod.yaml infra/services/status-page/health/settings.json \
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
