#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

ENV_ID=""
MODE=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --env)
      ENV_ID="$2"
      shift 2
      ;;
    --mode)
      MODE="$2"
      shift 2
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 1
      ;;
  esac
done

if [[ -z "$ENV_ID" || -z "$MODE" ]]; then
  echo "Usage: $0 --env <env_id> --mode <crash|pause|network|recover|stress>" >&2
  exit 1
fi

require_env_exists "$ENV_ID"
CONTAINER_NAME="$(load_state_value "$ENV_ID" container_name)"
NETWORK_NAME="$(load_state_value "$ENV_ID" network_name)"

if [[ "$CONTAINER_NAME" == "$SANDBOX_NGINX_CONTAINER" || "$CONTAINER_NAME" == *daemon* ]]; then
  echo "Refusing to target protected container" >&2
  exit 1
fi

case "$MODE" in
  crash)
    docker kill "$CONTAINER_NAME" >/dev/null
    update_state "$ENV_ID" status '"crashed"'
    ;;
  pause)
    docker pause "$CONTAINER_NAME" >/dev/null
    update_state "$ENV_ID" status '"paused"'
    ;;
  network)
    docker network disconnect "$NETWORK_NAME" "$CONTAINER_NAME" >/dev/null
    update_state "$ENV_ID" status '"network_disconnected"'
    ;;
  recover)
    if docker ps -a --format '{{.Names}}' | grep -qx "$CONTAINER_NAME"; then
      docker unpause "$CONTAINER_NAME" >/dev/null 2>&1 || true
      docker start "$CONTAINER_NAME" >/dev/null 2>&1 || true
      docker network connect "$NETWORK_NAME" "$CONTAINER_NAME" >/dev/null 2>&1 || true
    fi
    update_state "$ENV_ID" status '"running"'
    update_state "$ENV_ID" consecutive_failures '0'
    ;;
  stress)
    docker exec "$CONTAINER_NAME" sh -c "yes > /dev/null" >/dev/null 2>&1 &
    update_state "$ENV_ID" status '"stressed"'
    ;;
  *)
    echo "Unsupported mode: $MODE" >&2
    exit 1
    ;;
esac

echo "Applied ${MODE} outage simulation to ${ENV_ID}"

