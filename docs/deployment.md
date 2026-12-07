# Deployment notes — Session 14 / Exercise 01

## image

- Repository: `grafana/grafana` (official open-source)
- Tag: `13.3.2` (pinned; no `latest`)
- Image ID / digest: `sha256:81556409ba48b2b922e0adb69a2511337d8ba7578f11962eefa6149a2d815101`
- Grafana CLI version: `grafana version 13.3.2`
- Health response: `{"database":"ok","version":"13.3.2","commit":"bd754986872f554d30a147ebd605a7fe15881a28"}`

## Runtime facts

| Item | Value |
|---|---|
| Compose project | `ss13-compose-monitoring` |
| Runtime dir (Ubuntu) | `/home/deploy/ss13-bai-04` |
| Network | `ss13-compose-monitoring_default` / `e6b5a480fc76` / `172.19.0.0/16` |
| Prometheus IP | `172.19.0.3` |
| Backend IP | `172.19.0.2` |
| Grafana IP | `172.19.0.4` |
| Prometheus volume | `ss13-bai-01_prometheus-data` (external, preserved) |
| Grafana volume | `ss13-compose-monitoring_grafana-data` |
| Grafana UID (data source) | `eg6ipawtj99mod` |

## Backup before change

```
/home/deploy/ss13-bai-04/backups/docker-compose.yml.before-grafana-20261207T033647Z
/home/deploy/ss13-bai-04/backups/docker-compose.migration.yml.before-grafana-20261207T033647Z
```

## Deployment sequence (actual)

1. Verify VM up, IP `192.168.122.187`, both Prometheus targets UP.
2. Backup runtime Compose files.
3. Copy extended `docker-compose.yml` into runtime dir; add `GRAFANA_VERSION=13.3.2` to runtime `.env`.
4. `docker compose -p ss13-compose-monitoring -f docker-compose.yml -f docker-compose.migration.yml config -q`
5. `docker pull grafana/grafana:13.3.2`
6. `docker compose ... up -d --no-deps grafana`
7. Verify `docker compose ps`, `docker logs`, `/api/health`.
8. SSH tunnels on physical host for 3000 and 9090.
9. GUI login, password change, Prometheus data source, Save & test.
10. DNS check from Grafana container, PromQL queries in Explore.
11. Restart only Grafana, verify persistence.
12. Security tests, evidence, GitHub submission.

## Troubleshooting

- `localhost:9090` connection refused in data source → use service name `prometheus:9090`.
- Health returns `Connection reset by peer` right after start → wait for SQLite migrations to finish (~15 s).
- If GUI session lost after relaunching Chrome, sign in again with the password set by the user.
- Do not run `docker compose down -v`, `docker system prune`, or delete volumes.
- Do not change compose project name; doing so would create duplicate containers/volumes.
