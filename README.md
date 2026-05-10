# DevOps Sandbox

Self-service ephemeral environments on a single Linux VM using Docker, Nginx, Bash, and Python.

## Architecture

```text
                    +------------------------------+
                    |         Host VM              |
                    |                              |
Client ---> :80 --->| Nginx container             |
                    |   - mounts nginx/conf.d     |
                    |   - joins each env network  |
                    |                              |
API ---> :8080 ---> | Flask control API           |
                    | Cleanup daemon + poller     |
                    |                              |
                    | env-abc123 network          |
                    |   \-> app container         |
                    | env-def456 network          |
                    |   \-> app container         |
                    +------------------------------+
```

## Prerequisites

- Linux VM with Docker and Docker Compose
- Python 3
- GNU Make

## Quick Start

1. `cp .env.example .env`
2. `make up`
3. `make create`
4. Open the printed environment URL

## Network Approach

Each sandbox environment gets its own Docker bridge network named `sandbox-net-$ENV_ID`. The app container starts inside that dedicated network. The shared Nginx container is then attached to the same per-env network so it can proxy traffic to the app container by container name. When an environment is destroyed, the app container is removed, Nginx is disconnected from that env network, the network is deleted, and the matching route file is removed from `nginx/conf.d/`.

## Log Shipping

This project uses the simple log shipping approach. During environment creation, `docker logs -f $CONTAINER_ID >> logs/$ENV_ID/app.log &` is started in the background and its PID is saved in the env state file. During destroy, that PID is terminated before cleanup so zombie log followers do not accumulate.

Query logs with:

`make logs ENV=env-abc123`

## Demo Walkthrough

1. Run `make up`
2. Run `make create` and supply a name plus optional TTL
3. Visit the printed URL and confirm the app responds
4. Check API state with `curl http://localhost:8080/envs`
5. Watch health status with `make health`
6. Simulate an outage with `make simulate ENV=env-abc123 MODE=crash`
7. Wait for the monitor to mark the env degraded after 3 failures
8. Recover it with `make simulate ENV=env-abc123 MODE=recover`
9. Destroy it manually with `make destroy ENV=env-abc123` or let TTL cleanup remove it automatically

## Control API

- `POST /envs`
- `GET /envs`
- `DELETE /envs/<id>`
- `GET /envs/<id>/logs`
- `GET /envs/<id>/health`
- `POST /envs/<id>/outage`

## Known Limitations

- `stress` mode starts a simple busy loop instead of using `stress-ng`.
- The API runs as a host process managed by `nohup`, not a container.
- Path-based routing is used for simplicity, so environment URLs are `/env/<id>/`.
- Health polling uses the front-door URL, which is useful operationally but depends on Nginx availability.
