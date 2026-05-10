#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"
ensure_dirs

ENV_ID="${1:-}"
if [[ -z "$ENV_ID" ]]; then
  echo "Usage: $0 <env_id>" >&2
  exit 1
fi

require_env_exists "$ENV_ID"

STATE_FILE="$(env_state_file "$ENV_ID")"
CONTAINER_NAME="$(load_state_value "$ENV_ID" container_name)"
NETWORK_NAME="$(load_state_value "$ENV_ID" network_name)"
LOG_PID="$(load_state_value "$ENV_ID" log_pid)"
ARCHIVE_DIR="${LOGS_DIR}/archived/${ENV_ID}"
NGINX_CONF="${NGINX_DIR}/${ENV_ID}.conf"
ENV_LOG_DIR="${LOGS_DIR}/${ENV_ID}"

if [[ -n "$LOG_PID" ]] && kill -0 "$LOG_PID" 2>/dev/null; then
  kill "$LOG_PID" 2>/dev/null || true
  wait "$LOG_PID" 2>/dev/null || true
fi

docker ps -a --filter "label=sandbox.env=${ENV_ID}" --format '{{.ID}}' | while read -r container_id; do
  if [[ -n "$container_id" ]]; then
    docker rm -f "$container_id" >/dev/null || true
  fi
done

docker network disconnect "$NETWORK_NAME" "$SANDBOX_NGINX_CONTAINER" >/dev/null 2>&1 || true
docker network rm "$NETWORK_NAME" >/dev/null 2>&1 || true

rm -f "$NGINX_CONF"
reload_nginx

mkdir -p "$ARCHIVE_DIR"
if [[ -d "$ENV_LOG_DIR" ]]; then
  find "$ENV_LOG_DIR" -maxdepth 1 -type f -exec mv {} "$ARCHIVE_DIR"/ \;
  rmdir "$ENV_LOG_DIR" 2>/dev/null || true
fi

rm -f "$STATE_FILE"

echo "Destroyed ${ENV_ID}"

