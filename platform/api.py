#!/usr/bin/env python3
import json
import os
import subprocess
import time
from pathlib import Path

from flask import Flask, jsonify, request

ROOT_DIR = Path(__file__).resolve().parents[1]
ENVS_DIR = ROOT_DIR / "envs"
LOGS_DIR = ROOT_DIR / "logs"
PLATFORM_DIR = ROOT_DIR / "platform"

app = Flask(__name__)


def load_state(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def state_path(env_id: str) -> Path:
    return ENVS_DIR / f"{env_id}.json"


def read_tail(path: Path, limit: int) -> list[str]:
    if not path.exists():
        return []
    return path.read_text(encoding="utf-8").splitlines()[-limit:]


def ttl_remaining(state: dict) -> int:
    return max(0, state["created_at"] + state["ttl"] - int(time.time()))


@app.post("/envs")
def create_env():
    payload = request.get_json(silent=True) or {}
    name = payload.get("name") or request.form.get("name")
    ttl = str(payload.get("ttl") or request.form.get("ttl") or os.getenv("SANDBOX_DEFAULT_TTL", "1800"))
    if not name:
      return jsonify(error="name is required"), 400
    proc = subprocess.run(
        [str(PLATFORM_DIR / "create_env.sh"), name, ttl],
        cwd=ROOT_DIR,
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        return jsonify(error=proc.stderr.strip() or proc.stdout.strip()), 500
    return jsonify(message=proc.stdout.strip()), 201


@app.get("/envs")
def list_envs():
    envs = []
    for path in sorted(ENVS_DIR.glob("*.json")):
        state = load_state(path)
        state["ttl_remaining"] = ttl_remaining(state)
        envs.append(state)
    return jsonify(envs)


@app.delete("/envs/<env_id>")
def destroy_env(env_id: str):
    proc = subprocess.run(
        [str(PLATFORM_DIR / "destroy_env.sh"), env_id],
        cwd=ROOT_DIR,
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        return jsonify(error=proc.stderr.strip() or proc.stdout.strip()), 404
    return jsonify(message=proc.stdout.strip())


@app.get("/envs/<env_id>/logs")
def env_logs(env_id: str):
    return jsonify(lines=read_tail(LOGS_DIR / env_id / "app.log", 100))


@app.get("/envs/<env_id>/health")
def env_health(env_id: str):
    return jsonify(lines=read_tail(LOGS_DIR / env_id / "health.log", 10))


@app.post("/envs/<env_id>/outage")
def env_outage(env_id: str):
    payload = request.get_json(silent=True) or {}
    mode = payload.get("mode")
    if not mode:
        return jsonify(error="mode is required"), 400
    proc = subprocess.run(
        [str(PLATFORM_DIR / "simulate_outage.sh"), "--env", env_id, "--mode", mode],
        cwd=ROOT_DIR,
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        return jsonify(error=proc.stderr.strip() or proc.stdout.strip()), 400
    return jsonify(message=proc.stdout.strip())


if __name__ == "__main__":
    app.run(
        host=os.getenv("SANDBOX_API_HOST", "0.0.0.0"),
        port=int(os.getenv("SANDBOX_API_PORT", "8080")),
    )

