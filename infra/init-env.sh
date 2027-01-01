#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
env_name="${1:-dev}"
case "$env_name" in dev|prod) ;; *) echo "Use dev or prod"; exit 2 ;; esac
umask 077
for module in . traefik games minecraft services smithers-panel backup; do
  example="$module/.env.$env_name.example"
  target="$module/.env.$env_name"
  if [[ -e "$target" ]]; then
    printf 'Keeping %s\n' "$target"
    continue
  fi
  if [[ "$env_name" == prod ]]; then
    cp -- "$example" "$target"
  else
    command -v openssl >/dev/null || { echo 'openssl is required'; exit 2; }
    while IFS= read -r line || [[ -n "$line" ]]; do
      case "$line" in
        DB_PASSWORD=|DB_ROOT_PASSWORD=|JWT_SECRET=|BACKUP_HOOK_TOKEN=|COUCHDB_PASSWORD=|GTNH_RCON_PASSWORD=|ATM10_RCON_PASSWORD=|VANILLAPLUS_RCON_PASSWORD=)
          printf '%s%s\n' "$line" "$(openssl rand -hex 32)" ;;
        *) printf '%s\n' "$line" ;;
      esac
    done < "$example" > "$target"
  fi
  printf 'Created %s\n' "$target"
done
echo 'No existing files overwritten. Set external credentials separately; PROD values remain blank.'
echo "Next: bash ./check-env.sh $env_name [profile ...]"
