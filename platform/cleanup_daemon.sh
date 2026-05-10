#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"
ensure_dirs

CLEANUP_LOG="${LOGS_DIR}/cleanup.log"

log_line() {
  printf '%s %s\n' "$(timestamp)" "$1" | tee -a "$CLEANUP_LOG"
}

log_line "cleanup daemon started"

while true; do
  shopt -s nullglob
  for state_file in "${ENVS_DIR}"/*.json; do
    env_id="$(basename "$state_file" .json)"
    created_at="$(python3 "$STATE_HELPER" get "$state_file" created_at)"
    ttl="$(python3 "$STATE_HELPER" get "$state_file" ttl)"
    now="$(date +%s)"
    expires_at=$((created_at + ttl))
    if (( now > expires_at )); then
      log_line "ttl expired for ${env_id}; destroying environment"
      if "${ROOT_DIR}/platform/destroy_env.sh" "$env_id" >>"$CLEANUP_LOG" 2>&1; then
        log_line "destroyed ${env_id}"
      else
        log_line "failed to destroy ${env_id}"
      fi
    fi
  done
  sleep "$SANDBOX_CLEANUP_INTERVAL"
done

