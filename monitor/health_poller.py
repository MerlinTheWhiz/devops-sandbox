#!/usr/bin/env python3
import json
import os
import subprocess
import time
from pathlib import Path
from urllib import error, request

ROOT_DIR = Path(__file__).resolve().parents[1]
ENVS_DIR = ROOT_DIR / "envs"
LOGS_DIR = ROOT_DIR / "logs"
STATE_HELPER = ROOT_DIR / "platform" / "state_utils.py"
INTERVAL = int(os.getenv("SANDBOX_HEALTH_INTERVAL", "30"))


def load_state(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def write_state(path: Path, payload: dict) -> None:
    subprocess.run(
        ["python3", str(STATE_HELPER), "create", str(path), json.dumps(payload)],
        check=True,
    )


def check_env(state_path: Path) -> None:
    state = load_state(state_path)
    env_id = state["id"]
    log_dir = LOGS_DIR / env_id
    log_dir.mkdir(parents=True, exist_ok=True)
    health_log = log_dir / "health.log"
    url = f"{state['url'].rstrip('/')}/health"
    started = time.perf_counter()
    status_code = 0
    ok = False
    try:
        with request.urlopen(url, timeout=10) as response:
            status_code = response.status
            ok = 200 <= status_code < 300
    except error.HTTPError as exc:
        status_code = exc.code
    except Exception:
        status_code = 0
    latency_ms = round((time.perf_counter() - started) * 1000, 2)
    timestamp = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
    health_log.open("a", encoding="utf-8").write(
        json.dumps(
            {
                "timestamp": timestamp,
                "status": status_code,
                "latency_ms": latency_ms,
            }
        )
        + "\n"
    )

    failures = 0 if ok else int(state.get("consecutive_failures", 0)) + 1
    state["consecutive_failures"] = failures
    if ok:
        state["status"] = "running"
    elif failures >= 3:
        state["status"] = "degraded"
        print(f"[WARN] {env_id} marked degraded after {failures} consecutive failures")
    write_state(state_path, state)


def main() -> None:
    print("health poller started", flush=True)
    while True:
        for state_path in sorted(ENVS_DIR.glob("*.json")):
            check_env(state_path)
        time.sleep(INTERVAL)


if __name__ == "__main__":
    main()
