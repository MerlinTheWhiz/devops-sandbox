#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"
ensure_dirs

NAME="${1:-}"
TTL="${2:-$SANDBOX_DEFAULT_TTL}"

if [[ -z "$NAME" ]]; then
  echo "Usage: $0 <name> [ttl_seconds]" >&2
  exit 1
fi

ENV_ID="env-$(python3 - <<'PY'
import secrets
print(secrets.token_hex(3))
PY
)"
CONTAINER_NAME="$(container_name_for_env "$ENV_ID")"
NETWORK_NAME="$(network_name_for_env "$ENV_ID")"
STATE_FILE="$(env_state_file "$ENV_ID")"
LOG_DIR="${LOGS_DIR}/${ENV_ID}"
APP_LOG="${LOG_DIR}/app.log"
HEALTH_LOG="${LOG_DIR}/health.log"
NGINX_CONF="${NGINX_DIR}/${ENV_ID}.conf"
CREATED_AT="$(date +%s)"
ROUTE_PATH="$(route_path_for_env "$ENV_ID")"
ENV_URL="${SANDBOX_BASE_URL%/}${ROUTE_PATH}"
LOG_PID=""
CREATED_NETWORK=0
STARTED_CONTAINER=0
CONNECTED_NGINX=0
WROTE_CONF=0

cleanup_on_error() {
  if [[ -n "$LOG_PID" ]] && kill -0 "$LOG_PID" 2>/dev/null; then
    kill "$LOG_PID" 2>/dev/null || true
  fi
  if (( WROTE_CONF )); then
    rm -f "$NGINX_CONF"
    reload_nginx || true
  fi
  if (( CONNECTED_NGINX )); then
    docker network disconnect "$NETWORK_NAME" "$SANDBOX_NGINX_CONTAINER" >/dev/null 2>&1 || true
  fi
  if (( STARTED_CONTAINER )); then
    docker rm -f "$CONTAINER_NAME" >/dev/null 2>&1 || true
  fi
  if (( CREATED_NETWORK )); then
    docker network rm "$NETWORK_NAME" >/dev/null 2>&1 || true
  fi
}

trap cleanup_on_error ERR

mkdir -p "$LOG_DIR"
touch "$APP_LOG" "$HEALTH_LOG"

docker network create "$NETWORK_NAME" >/dev/null
CREATED_NETWORK=1

docker run -d \
  --name "$CONTAINER_NAME" \
  --network "$NETWORK_NAME" \
  --label "sandbox.env=$ENV_ID" \
  --label "sandbox.role=app" \
  -e "ENV_ID=$ENV_ID" \
  -e "PORT=$SANDBOX_APP_PORT" \
  "$SANDBOX_APP_IMAGE" >/dev/null
STARTED_CONTAINER=1

docker network connect "$NETWORK_NAME" "$SANDBOX_NGINX_CONTAINER" >/dev/null
CONNECTED_NGINX=1

cat >"$NGINX_CONF" <<EOF
location ${ROUTE_PATH} {
    proxy_pass http://${CONTAINER_NAME}:${SANDBOX_APP_PORT}/;
    proxy_http_version 1.1;
    proxy_set_header Host \$host;
    proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto \$scheme;
}
EOF
WROTE_CONF=1

reload_nginx

docker logs -f "$CONTAINER_NAME" >>"$APP_LOG" 2>&1 &
LOG_PID=$!

python3 "$STATE_HELPER" create "$STATE_FILE" "$(python3 - <<PY
import json
print(json.dumps({
    "id": "$ENV_ID",
    "name": "$NAME",
    "created_at": $CREATED_AT,
    "ttl": int("$TTL"),
    "status": "running",
    "container_name": "$CONTAINER_NAME",
    "network_name": "$NETWORK_NAME",
    "log_pid": $LOG_PID,
    "route_path": "$ROUTE_PATH",
    "url": "$ENV_URL",
    "consecutive_failures": 0
}))
PY
)"

trap - ERR

echo "Environment created:"
echo "  ID: ${ENV_ID}"
echo "  URL: ${ENV_URL}"
echo "  TTL: ${TTL} seconds"
