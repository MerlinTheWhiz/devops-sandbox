SHELL := /usr/bin/env bash
ROOT := $(CURDIR)
ENV_FILE := $(ROOT)/.env

ifneq ("$(wildcard $(ENV_FILE))","")
include $(ENV_FILE)
export
endif

SANDBOX_API_HOST ?= 0.0.0.0
SANDBOX_API_PORT ?= 8080
SANDBOX_HEALTH_INTERVAL ?= 30

.PHONY: up down create destroy logs health simulate clean

up:
	@if [[ ! -f .env ]]; then cp .env.example .env; fi
	@mkdir -p logs logs/archived logs/nginx envs nginx/conf.d
	@docker build -t $${SANDBOX_APP_IMAGE:-devops-sandbox-demo-app:latest} app
	@docker compose up -d nginx
	@nohup python3 platform/api.py > logs/api.log 2>&1 & echo $$! > logs/api.pid
	@nohup bash platform/cleanup_daemon.sh > /dev/null 2>&1 & echo $$! > logs/cleanup.pid
	@nohup python3 monitor/health_poller.py > logs/health_poller.log 2>&1 & echo $$! > logs/health_poller.pid
	@echo "Platform started. API on http://localhost:$${SANDBOX_API_PORT:-8080}"

down:
	@for state in envs/*.json; do \
		[[ -f "$$state" ]] || continue; \
		bash platform/destroy_env.sh "$$(basename "$$state" .json)"; \
	done
	@for pidfile in logs/api.pid logs/cleanup.pid logs/health_poller.pid; do \
		if [[ -f "$$pidfile" ]]; then kill "$$(cat "$$pidfile")" 2>/dev/null || true; rm -f "$$pidfile"; fi; \
	done
	@docker compose down

create:
	@read -rp "Environment name: " NAME; \
	read -rp "TTL in seconds [1800]: " TTL; \
	bash platform/create_env.sh "$$NAME" "$${TTL:-1800}"

destroy:
	@bash platform/destroy_env.sh "$(ENV)"

logs:
	@tail -n 100 -f "logs/$(ENV)/app.log"

health:
	@python3 -c 'import json; from pathlib import Path; [print(f"{state['\''id'\'']}: {state['\''status'\'']} ({state['\''name'\'']})") for state in [json.loads(path.read_text()) for path in sorted(Path("envs").glob("*.json"))]]'

simulate:
	@bash platform/simulate_outage.sh --env "$(ENV)" --mode "$(MODE)"

clean: down
	@rm -rf logs/* envs/* nginx/conf.d/*
	@mkdir -p logs/archived logs/nginx envs nginx/conf.d
	@touch logs/.gitkeep logs/archived/.gitkeep envs/.gitkeep nginx/conf.d/.gitkeep
