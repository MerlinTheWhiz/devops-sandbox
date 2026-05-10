#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ -f "$ROOT_DIR/.env" ]]; then
  # shellcheck disable=SC1091
  source "$ROOT_DIR/.env"
fi

export ROOT_DIR
export ENVS_DIR="${ROOT_DIR}/envs"
export LOGS_DIR="${ROOT_DIR}/logs"
export NGINX_DIR="${ROOT_DIR}/nginx/conf.d"
export STATE_HELPER="${ROOT_DIR}/platform/state_utils.py"

export SANDBOX_BASE_URL="${SANDBOX_BASE_URL:-http://localhost}"
export SANDBOX_DEFAULT_TTL="${SANDBOX_DEFAULT_TTL:-1800}"
export SANDBOX_APP_IMAGE="${SANDBOX_APP_IMAGE:-devops-sandbox-demo-app:latest}"
export SANDBOX_APP_PORT="${SANDBOX_APP_PORT:-8000}"
export SANDBOX_NGINX_CONTAINER="${SANDBOX_NGINX_CONTAINER:-devops-sandbox-nginx}"
export SANDBOX_PLATFORM_NETWORK="${SANDBOX_PLATFORM_NETWORK:-devops-sandbox-platform}"
export SANDBOX_HEALTH_INTERVAL="${SANDBOX_HEALTH_INTERVAL:-30}"
export SANDBOX_CLEANUP_INTERVAL="${SANDBOX_CLEANUP_INTERVAL:-60}"

ensure_dirs() {
  mkdir -p "$ENVS_DIR" "$LOGS_DIR" "$LOGS_DIR/archived" "$NGINX_DIR"
}

env_state_file() {
  printf "%s/%s.json\n" "$ENVS_DIR" "$1"
}

load_state_value() {
  python3 "$STATE_HELPER" get "$(env_state_file "$1")" "$2"
}

update_state() {
  local env_id="$1"
  local key="$2"
  local value="$3"
  python3 "$STATE_HELPER" update "$(env_state_file "$env_id")" "$key" "$value"
}

timestamp() {
  date -u +"%Y-%m-%dT%H:%M:%SZ"
}

require_env_exists() {
  local env_id="$1"
  if [[ ! -f "$(env_state_file "$env_id")" ]]; then
    echo "Environment ${env_id} does not exist" >&2
    exit 1
  fi
}

reload_nginx() {
  if docker ps --format '{{.Names}}' | grep -qx "$SANDBOX_NGINX_CONTAINER"; then
    docker exec "$SANDBOX_NGINX_CONTAINER" nginx -s reload >/dev/null
  fi
}

container_name_for_env() {
  printf "sandbox-app-%s\n" "$1"
}

network_name_for_env() {
  printf "sandbox-net-%s\n" "$1"
}

route_path_for_env() {
  printf "/env/%s/\n" "$1"
}

health_url_for_env() {
  printf "%s/env/%s/health\n" "$SANDBOX_BASE_URL" "$1"
}
