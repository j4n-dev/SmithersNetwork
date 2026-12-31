#!/usr/bin/env bash
# Read-only preflight. Names missing or unsafe settings and never prints configured values.
# It checks the base stack plus the profiles given here or listed in COMPOSE_PROFILES.
set -uo pipefail
cd "$(dirname "$0")" || exit 2

usage() {
  echo "Usage: bash ./check-env.sh dev|prod [profile ...]"
  echo "Profiles: gtnh atm10 factorio 7dtd panel backup backup-cli beszel-agent, or all"
}

env_name="${1:-}"
case "$env_name" in
  dev|prod) shift ;;
  *) usage >&2; exit 2 ;;
esac

errors=0
warnings=0
fail() { printf 'MISSING  %s\n' "$*"; errors=$((errors + 1)); }
warn() { printf 'WARNING  %s\n' "$*"; warnings=$((warnings + 1)); }

# Read one key without sourcing the file: last assignment, no comment, no surrounding quotes.
get() {
  [[ -f "$1" ]] || return 0
  sed -n "s/^$2=//p" "$1" | tail -n 1 | tr -d '\r' |
    sed -e "/^[\"']/!s/[[:space:]]#.*//" -e 's/[[:space:]]*$//' -e 's/^"\(.*\)"$/\1/' -e "s/^'\(.*\)'\$/\1/"
}
has_key() { [[ -f "$1" ]] && grep -q "^$2=" "$1"; }
is_true() { case "${1,,}" in true|1|t|yes|on) return 0 ;; *) return 1 ;; esac; }
need() { [[ -n "$(get "$1" "$2")" ]] || fail "$1: $2 ($3)"; }
want() { [[ -n "$(get "$1" "$2")" ]] || warn "$1: $2 is blank ($3)"; }

root=".env.$env_name"
traefik="traefik/.env.$env_name"
minecraft="minecraft/.env.$env_name"
services="services/.env.$env_name"
panel="smithers-panel/.env.$env_name"
backup="backup/.env.$env_name"

for file in "$root" "$traefik" "games/.env.$env_name" "$minecraft" "$services" "$panel" "$backup"; do
  if [[ ! -f "$file" ]]; then
    fail "$file (run: bash ./init-env.sh $env_name)"
  elif [[ "$env_name" == prod && "$(uname -s)" == Linux ]]; then
    mode=$(stat -c %a "$file")
    [[ "$mode" == *0 ]] || warn "$file is accessible to every local user (use chmod 600)"
  fi
done
if ((errors > 0)); then
  echo "Preflight stopped: initialize the environment first."
  exit 1
fi

# Profiles from the command line must be known; unknown ones in the env file are only reported.
selected=" "
add_profile() {
  case "$1" in
    all|'*') selected=" gtnh atm10 factorio 7dtd panel backup backup-cli beszel-agent " ;;
    gtnh|atm10|factorio|7dtd|panel|backup|backup-cli|beszel-agent) selected+="$1 " ;;
    *) return 1 ;;
  esac
}
enabled() { [[ "$selected" == *" $1 "* ]]; }
for profile in "$@"; do
  add_profile "$profile" || { echo "Unknown profile: $profile" >&2; usage >&2; exit 2; }
done
IFS=',' read -ra configured <<< "$(get "$root" COMPOSE_PROFILES)"
for profile in ${configured[@]+"${configured[@]}"}; do
  add_profile "${profile// /}" || warn "$root: COMPOSE_PROFILES has an entry this script does not check"
done

# --- Base stack ---
for name in ENVIRONMENT COMPOSE_PROJECT_NAME; do
  [[ -z "${!name:-}" ]] || warn "the shell variable $name is set and overrides $root"
done
[[ "$(get "$root" ENVIRONMENT)" == "$env_name" ]] || fail "$root: ENVIRONMENT (must be $env_name)"
[[ "$(get "$root" COMPOSE_PROJECT_NAME)" == "smithers-$env_name" ]] ||
  fail "$root: COMPOSE_PROJECT_NAME (must be smithers-$env_name)"

case "$(get "$root" HOST_BIND)" in
  '') fail "$root: HOST_BIND (use 127.0.0.1 until commissioning)" ;;
  127.*) ;;
  *) warn "$root: HOST_BIND publishes the proxy and game ports beyond loopback; verify the provider and Docker-aware host filters for IPv4 and IPv6" ;;
esac

routes=0
check_route() { # FILE FLAG HOST_KEY
  is_true "$(get "$1" "$2")" || return 0
  routes=1
  local host
  host=$(get "$1" "$3")
  if [[ -z "$host" ]]; then
    fail "$1: $3 (required by $2)"
  elif [[ "$env_name" == prod && "$host" == *example.com ]]; then
    fail "$1: $3 (still the example domain, but $2 is on)"
  fi
}
check_route "$root" DASHBOARD_ENABLED DASHBOARD_HOST
check_route "$root" BESZEL_ROUTE_ENABLED BESZEL_HOST
if is_true "$(get "$root" DASHBOARD_ENABLED)"; then
  need "$root" DASHBOARD_BASIC_AUTH "htpasswd entry in single quotes"
fi

replicas=$(get "$services" OBSIDIAN_REPLICAS)
if [[ "${replicas:-1}" != 0 ]]; then
  need "$services" COUCHDB_USER "database admin"
  need "$services" COUCHDB_PASSWORD "the database exits without it; or set OBSIDIAN_REPLICAS=0"
  check_route "$services" OBSIDIAN_ROUTE_ENABLED OBSIDIAN_HOST
fi
if enabled panel; then
  check_route "$panel" PANEL_ROUTE_ENABLED PANEL_HOST
fi

if [[ "$env_name" == prod && "$routes" == 1 ]]; then
  need "$traefik" TRAEFIK_CERTIFICATESRESOLVERS_LE_ACME_EMAIL "certificate account"
  if [[ "$(get "$traefik" TRAEFIK_CERTIFICATESRESOLVERS_LE_ACME_DNSCHALLENGE_PROVIDER)" == cloudflare ]]; then
    token="$(get "$traefik" CF_DNS_API_TOKEN)$(get "$traefik" CF_DNS_API_TOKEN_FILE)$(get "$traefik" CLOUDFLARE_DNS_API_TOKEN)"
    [[ -n "$token" ]] || fail "$traefik: CF_DNS_API_TOKEN (scoped DNS token)"
  fi
  if grep -Eq '^TRAEFIK_ENTRYPOINTS_WEBSECURE_HTTP_TLS_DOMAINS_[0-9]+_(MAIN|SANS)=.*example\.com' "$traefik"; then
    fail "$traefik: TRAEFIK_ENTRYPOINTS_WEBSECURE_HTTP_TLS_DOMAINS_* (still the example domain)"
  fi
fi

# --- Monitoring agent ---
if enabled beszel-agent; then
  need "$root" BESZEL_KEY "shown when adding a system in the hub"
  need "$root" BESZEL_TOKEN "shown when adding a system in the hub"
fi

# --- Minecraft ---
check_minecraft() { # KEY_PREFIX
  if is_true "$(get "$minecraft" "$1_ENABLE_WHITELIST")"; then
    want "$minecraft" "$1_WHITELIST" "whitelist is on, so nobody can join until players are listed"
  elif [[ -z "$(get "$minecraft" "$1_WHITELIST")" ]]; then
    warn "$minecraft: $1_ENABLE_WHITELIST is not on, so anyone who can reach the port may be able to join"
  fi
  want "$minecraft" "$1_RCON_PASSWORD" "remote console and panel save hooks need it"
}
if enabled gtnh || enabled atm10; then
  if ! has_key "$minecraft" MINECRAFT_EULA; then
    warn "$minecraft: MINECRAFT_EULA is absent; earlier acceptance is assumed, add the key to make it explicit"
  elif ! is_true "$(get "$minecraft" MINECRAFT_EULA)"; then
    fail "$minecraft: MINECRAFT_EULA (read https://aka.ms/MinecraftEULA and set TRUE only if you accept it)"
  fi
fi
if enabled gtnh; then check_minecraft GTNH; fi
if enabled atm10; then
  check_minecraft ATM10
  need "$minecraft" CURSEFORGE_API_KEY "modpack installer; keep it in single quotes"
fi

# --- Paths used by the panel and backup modules ---
resolve() { # MODULE PATH: Compose resolves relative paths from the module directory
  case "$2" in
    /*|[A-Za-z]:/*) printf '%s' "$2" ;;
    *) printf '%s/%s' "$1" "$2" ;;
  esac
}
need_dir() { [[ -d "$1" ]] || fail "directory: $2"; }

if enabled panel || enabled backup; then
  # Compose mounts every listed game path, so unused games need an empty directory.
  for dir in "minecraft/data/$env_name/gtnh/data" "minecraft/data/$env_name/atm10/data" \
             "games/data/$env_name/factorio" "games/data/$env_name/7dtd"; do
    need_dir "$dir" "$dir (restore it, or create it empty if the game is unused)"
  done
fi

if enabled backup || enabled backup-cli; then
  need "$backup" BACKUP_REPOSITORY_ROOT "repository root"
  repositories=$(resolve backup "$(get "$backup" BACKUP_REPOSITORY_ROOT)")
  need_dir "$repositories" "the path in $backup: BACKUP_REPOSITORY_ROOT"
  need_dir "backup/data/$env_name/private-staging" "backup/data/$env_name/private-staging"
  if [[ -d "$repositories" && ! -f "$repositories/games/config" ]]; then
    warn "no initialized games repository below BACKUP_REPOSITORY_ROOT; check that its disk is mounted before initializing one"
  fi
fi
if enabled backup-cli; then
  need_dir "backup/data/$env_name/secrets" "backup/data/$env_name/secrets"
fi
if enabled backup && ! enabled panel; then
  want "$root" BACKUP_HOOK_TOKEN "consistency hooks cancel every snapshot without it"
fi

# --- Panel ---
check_length() { # FILE KEY
  local value
  value=$(get "$1" "$2")
  [[ -z "$value" || ${#value} -ge 32 ]] || warn "$1: $2 is shorter than 32 characters"
}
if enabled panel; then
  need "$panel" DB_PASSWORD "database user"
  need "$panel" DB_ROOT_PASSWORD "database root"
  need "$panel" JWT_SECRET "independent random value"
  check_length "$panel" JWT_SECRET
  need "$root" BACKUP_HOOK_TOKEN "independent random value"
  check_length "$root" BACKUP_HOOK_TOKEN
  if [[ "$env_name" == prod ]]; then
    need "$panel" DISCORD_CLIENT_ID "OAuth application"
    need "$panel" DISCORD_CLIENT_SECRET "OAuth application"
  else
    want "$panel" DISCORD_CLIENT_ID "login does not work without it"
    want "$panel" DISCORD_CLIENT_SECRET "login does not work without it"
  fi
  want "$panel" DEFAULT_ADMIN_DISCORD_ID "initial administrator"

  source_dir=$(get "$panel" PANEL_SOURCE_DIR)
  source_dir=$(resolve smithers-panel "${source_dir:-./source}")
  for file in backend/Dockerfile frontend/Dockerfile \
              ops/docker-socket-proxy/haproxy.cfg ops/docker-socket-proxy/scope.lua; do
    [[ -f "$source_dir/$file" ]] || fail "panel checkout: $file below PANEL_SOURCE_DIR"
  done

  need_dir "smithers-panel/data/$env_name/files" "smithers-panel/data/$env_name/files"
  games_repo=$(get "$panel" RESTIC_REPO_PATH)
  games_repo=$(resolve smithers-panel "${games_repo:-../backup/data/$env_name/repositories/games}")
  need_dir "$games_repo" "the path in $panel: RESTIC_REPO_PATH"
  need_dir "$games_repo/locks" "locks below the path in $panel: RESTIC_REPO_PATH"
  password_file=$(get "$panel" RESTIC_PASSWORD_PATH)
  password_file=$(resolve smithers-panel "${password_file:-../backup/data/$env_name/secrets/games-password}")
  [[ -s "$password_file" ]] || fail "non-empty file: the path in $panel: RESTIC_PASSWORD_PATH"
fi

printf 'Preflight for %s:%s%d missing, %d warnings. No values were printed.\n' \
  "$env_name" "$selected" "$errors" "$warnings"
((errors == 0))
