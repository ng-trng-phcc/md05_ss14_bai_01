#!/usr/bin/env bash
# Quick verification for the Session 14 stack. Run from the Ubuntu Docker host.
# No credentials are stored here.
set -euo pipefail

ROOT="${SS14_RUNTIME_DIR:-/home/deploy/ss13-bai-04}"
PROJECT="ss13-compose-monitoring"
cd "$ROOT"
COMPOSE=(docker compose -p "$PROJECT" -f docker-compose.yml -f docker-compose.migration.yml)

echo "=== compose config ==="
"${COMPOSE[@]}" config -q && echo OK

echo "=== services ==="
"${COMPOSE[@]}" ps

echo "=== grafana health ==="
curl -fsS http://127.0.0.1:3000/api/health; echo

echo "=== prometheus targets ==="
curl -fsS http://127.0.0.1:9090/api/v1/targets \
  | python3 -c 'import json,sys; [print(t["labels"].get("job"), t["health"]) for t in json.load(sys.stdin)["data"]["activeTargets"]]'

echo "=== PromQL: up ==="
curl -fsSG http://127.0.0.1:9090/api/v1/query --data-urlencode 'query=up' \
  | python3 -c 'import json,sys; [print(m["labels"].get("job"), m["value"][1]) for m in json.load(sys.stdin)["data"]["result"]]'

echo "=== docker DNS from grafana ==="
docker exec "${PROJECT}-grafana-1" sh -c 'getent hosts prometheus; wget -qO- http://prometheus:9090/-/ready; echo'

echo "=== grafana volume ==="
docker inspect "${PROJECT}-grafana-1" --format '{{(index .Mounts 0).Name}} -> {{(index .Mounts 0).Destination}}'
