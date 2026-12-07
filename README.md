# Module 05 — Session 14 — Bài 01: Grafana và Prometheus Data Source

Repo: `md05_ss14_bai_01` · GitHub: `ng-trng-phcc/md05_ss14_bai_01` · Branch: `main`

## 1. Mục tiêu bài tập

- Mở rộng stack giám sát đã có từ Session 13 bằng dịch vụ **Grafana**.
- Publish cổng **3000** trên `127.0.0.1`, chỉ truy cập qua SSH tunnel.
- Đăng nhập Grafana bằng tài khoản admin mặc định, sau đó **đổi mật khẩu** theo hướng dẫn của giao diện.
- Thêm **Prometheus** làm data source **qua giao diện Grafana (GUI)** với URL `http://prometheus:9090`.
- Chứng minh `localhost:9090` là sai và `prometheus:9090` là đúng.
- Truy vấn metric thật (PromQL) trong Grafana Explore.
- Kiểm tra persistence sau khi **chỉ restart Grafana**.
- Nộp cấu hình, bằng chứng ảnh và GitHub Release.

## 2. Hạ tầng kế thừa từ Session 13

| Thành phần | Giá trị thực tế |
|---|---|
| Máy vật lý | openSUSE Tumbleweed + Hyprland |
| VM | `rikkei-staging` (đã khởi động lại trong bài này, không tạo mới) |
| Guest | `staging-server`, Ubuntu 22.04.5 LTS, IP `192.168.122.187` |
| Tài nguyên | 2 vCPU, 2 GB RAM (1,4 GiB available trước khi deploy), 20 GiB disk (16 GiB free) |
| Người dùng | `deploy` (alias SSH `rikkei-deploy`), `ubuntu` (alias `rikkei-staging`, sudo) |
| Compose project | `ss13-compose-monitoring` |
| Runtime directory | `/home/deploy/ss13-bai-04/` |
| Compose files | `docker-compose.yml` + `docker-compose.migration.yml` |
| Mạng Compose | `ss13-compose-monitoring_default`, `e6b5a480fc76`, `172.19.0.0/16` |
| Prometheus | `prom/prometheus:v3.16.0`, volume `ss13-bai-01_prometheus-data` |
| Backend | `ss13-ecommerce-api:1.0`, chỉ `expose: 8080` (không publish ra host) |
| Node Exporter | `ss13-node-exporter`, chạy độc lập, `network_mode: host`, scrape qua `host.docker.internal:9100` |
| Firewall | UFW active; rule Docker-aware `ss13-bai04-node-scrape` vẫn giữ nguyên |
| SSH | `PermitRootLogin no`, `PasswordAuthentication no` |

Trước khi deploy, cả hai target đều UP: `up{job="backend"} == 1`, `up{job="node"} == 1`.
Dữ liệu lịch sử Prometheus vẫn truy vấn được (`query_range` từ 2026-12-01 → 2026-12-07 có điểm dữ liệu).

## 3. Vai trò của Grafana

Grafana là **lớp trực quan hóa và truy vấn**. Grafana **không** thực hiện scrape và **không** lưu trữ time series của ứng dụng. Grafana gửi PromQL tới Prometheus, nhận kết quả và hiển thị biểu đồ/bảng.

## 4. Grafana so với Prometheus

| Prometheus | Grafana |
|---|---|
| Thu thập (scrape) metric theo chu kỳ | Truy vấn metric qua PromQL |
| Lưu time series trong TSDB | Không lưu time series; chỉ lưu cấu hình/dashboard/user trong SQLite |
| Có UI cơ bản + API `/api/v1/query` | UI trực quan, dashboard, Explore, alerting |
| Chạy trong container `prometheus` | Chạy trong container `grafana` |

## 5. Cấu hình Docker Compose đầy đủ

File `docker-compose.yml` (giữ nguyên project `ss13-compose-monitoring` để **không** tạo duplicate container/network/volume):

```yaml
name: ss13-compose-monitoring
services:
  ecommerce-api:
    build:
      context: ./backend
    image: ss13-ecommerce-api:1.0
    expose:
      - "8080"
    restart: unless-stopped
    mem_limit: 512m
    cap_drop: [ALL]
    security_opt: [no-new-privileges:true]

  prometheus:
    image: prom/prometheus:${PROMETHEUS_VERSION:-v3.16.0}
    ports:
      - "127.0.0.1:9090:9090"
    extra_hosts:
      - "host.docker.internal:host-gateway"
    command:
      - '--config.file=/etc/prometheus/prometheus.yml'
      - '--storage.tsdb.path=/prometheus'
      - '--web.enable-lifecycle'
      - '--no-config.auto-reload'
    volumes:
      - ./prometheus.yml:/etc/prometheus/prometheus.yml:ro
      - prometheus-data:/prometheus
    restart: unless-stopped

  grafana:
    image: grafana/grafana:${GRAFANA_VERSION:-13.3.2}
    ports:
      - "127.0.0.1:3000:3000"
    volumes:
      - grafana-data:/var/lib/grafana
    depends_on:
      - prometheus
    environment:
      GF_AUTH_ANONYMOUS_ENABLED: "false"
      GF_USERS_ALLOW_SIGN_UP: "false"
    restart: unless-stopped

volumes:
  prometheus-data:
  grafana-data:
```

`docker-compose.migration.yml` vẫn được dùng để giữ volume Prometheus lịch sử:

```yaml
volumes:
  prometheus-data:
    external: true
    name: ${EXISTING_PROMETHEUS_VOLUME:?Set verified historical volume in .env}
```

Không mount provisioning example vào instance chạy thật (tránh duplicate data source). File mẫu nằm tại `grafana/provisioning-example/datasources/prometheus.yml`.

## 6. Lưu trữ persistent của Grafana

- Mount: `grafana-data:/var/lib/grafana`
- Tên volume thực tế: `ss13-compose-monitoring_grafana-data`
- Source host: `/var/lib/docker/volumes/ss13-compose-monitoring_grafana-data/_data`
- Grafana lưu SQLite (`grafana.db`), session và cấu hình user/data source trong volume này, **ngoài writable layer** của container.
- Volume Prometheus `ss13-bai-01_prometheus-data` không bị thay đổi hay xóa.

## 7. Đăng nhập Grafana

1. Mở SSH tunnel (xem mục 18).
2. Truy cập `http://localhost:3000`.
3. Tài khoản ban đầu: `admin` / `admin`.
4. Grafana yêu cầu đổi mật khẩu — người dùng đã tự nhập mật khẩu mới trực tiếp trên browser; không lưu mật khẩu vào file, script, log hay ảnh.
5. Sau đổi mật khẩu, đăng nhập lại bằng mật khẩu mới. Không dùng `admin/admin` vĩnh viễn.

## 8. Các bước thêm Prometheus data source qua GUI

1. Sign in Grafana.
2. Chọn **Connections** ở menu trái.
3. Chọn **Add new connection**.
4. Tìm `Prometheus` trong ô search.
5. Chọn **Prometheus** (built-in data source, Grafana 13.x).
6. Chọn **Add new data source**.
7. Đổi tên thành `Prometheus` (Edit title → Save).
8. Ở **Prometheus server URL**, nhập `http://prometheus:9090`.
9. Giữ data source này làm **default** (nút `Remove default` cho thấy nó đang là default).
10. Chọn **Save & test** → thông báo: **Successfully queried the Prometheus API.**

## 9. URL data source đúng

```
http://prometheus:9090
```

Không dùng `http://localhost:9090`, IP tĩnh của container, IP VM, IP host vật lý hay `host.docker.internal` cho data source này.

## 10. Network namespace của Docker

Mỗi container có network namespace riêng. Khi Grafana chạy trong Docker, `localhost` trong cấu hình data source trỏ tới **chính namespace của container Grafana**, không phải host Ubuntu và không phải container Prometheus. Vì vậy `localhost:9090` không có Prometheus để kết nối.

## 11. Docker service DNS

Compose đặt tên service `prometheus` vào DNS nội bộ của network `ss13-compose-monitoring_default`. Cả Grafana và Prometheus cùng tham gia network default này, nên Grafana phân giải được `prometheus` → `172.19.0.3`. Kiểm tra thực tế từ trong container Grafana:

```
getent hosts prometheus      -> 172.19.0.3  prometheus
wget -qO- http://prometheus:9090/-/ready -> Prometheus Server is Ready.
```

## 12. Kết quả kết nối data source

- Thử-controlled với `http://localhost:9090` → thất bại thật:
  `Post "http://localhost:9090/api/v1/query": dial tcp [::1]:9090: connect: connection refused - There was an error returned querying the Prometheus API.`
- Sau khi sửa thành `http://prometheus:9090` → **Successfully queried the Prometheus API.**
- Data source UID: `eg6ipawtj99mod`; name `Prometheus`; default; access proxy (server-side).
- Không có data source duplicate hay broken.

## 13. Kết quả truy vấn PromQL thật qua Grafana

| Truy vấn | Kết quả |
|---|---|
| `up{job="backend"}` | `1` — series `{__name__="up", instance="ecommerce-api:8080", job="backend"}` |
| `jvm_memory_used_bytes{job="backend"}` | 8 series; ví dụ `area="heap", id="Eden Space"` = `9947240`, `Survivor Space` = `535224`, `Tenured Gen` = `17654192`, `CodeHeap 'non-nmethods'` = `1373056`, `Metaspace` = `38486528` (lần query sau đó Eden Space = `12340456`) |
| `up{job="node"}` | `1` — series `{instance="host.docker.internal:9100", job="node"}` |
| `node_memory_MemAvailable_bytes{job="node"}` | `1178836992` bytes |

Các giá trị trên đọc trực tiếp từ bảng kết quả Grafana Explore, không phải suy diễn từ Prometheus API.

## 14. Persistence

- Restart **chỉ Grafana**: `docker compose ... restart grafana`.
- Sau 15 giây `/api/health` trả về `{"database":"ok","version":"13.3.2",...}`.
- Data source `Prometheus` vẫn tồn tại, URL vẫn `http://prometheus:9090`, vẫn là default.
- Truy vấn `up{job="backend"}` trong Explore vẫn trả `1`.
- Container ID trước và sau restart: backend `3afc6395c78c`, prometheus `24c1cb0722c9`, grafana `8c126d6e5d35`, node-exporter `1d3fb73ac5b6` — **không đổi**.
- Prometheus target `backend` và `node` vẫn UP; dữ liệu lịch sử vẫn truy vấn được.

## 15. Bảo mật

- Grafana không expose ra internet: `127.0.0.1:3000->3000/tcp`, truy cập qua SSH tunnel.
- Test từ openSUSE tới `192.168.122.187:3000`, `:9090`, `:8080`, `:9100`: đều **không kết nối được**.
- Prometheus chỉ publish loopback `127.0.0.1:9090`; backend chỉ `expose 8080`; Node Exporter không có port binding public.
- UFW vẫn active (`deny incoming`, `allow outgoing`, `allow routed`), rule Docker-aware cũ giữ nguyên; **không mở port 3000**.
- SSH vẫn `PermitRootLogin no`, `PasswordAuthentication no`.
- `GF_AUTH_ANONYMOUS_ENABLED=false`, `GF_USERS_ALLOW_SIGN_UP=false`; request không auth tới `/api/datasources` trả `401`.
- **Lưu ý:** truy cập được qua mạng internal Docker không đồng nghĩa với authorization ứng dụng đầy đủ. Grafana là thành phần được tin cậy trong stack này; việc không expose cổng và dùng SSH tunnel là lớp kiểm soát truy cập bên ngoài.

## 16. Ảnh bằng chứng

Thư mục: `homework/session_14/exercise_01/`

| File | Nội dung |
|---|---|
| `01_grafana_compose.png` | VS Code mở `docker-compose.yml` với service grafana, image pin `13.3.2`, port 3000, volume, depends_on |
| `02_monitoring_stack_running.png` | Kitty: `docker compose ps` với 3 service |
| `03_grafana_login.png` | Trang login Grafana thật (không nhập mật khẩu) |
| `04_prometheus_datasource.png` | Tên `Prometheus`, URL `http://prometheus:9090` |
| `05_datasource_connection_success.png` | `Successfully queried the Prometheus API.` + nút `Remove default` |
| `06_grafana_explore_metrics.png` | Explore, datasource Prometheus, `up{job="backend"}` = 1 |
| `07_docker_network_verification.png` | Network default, `getent hosts prometheus`, `/-/ready`, API `up` |
| `08_grafana_persistence.png` | Sau restart: datasource Prometheus + query trả `1` |
| `09_localhost_connection_failure.png` | (Tùy chọn) Lỗi connection refused khi dùng `localhost:9090` |

Hash SHA-256: xem `homework/session_14/exercise_01/SHA256SUMS`.

## 17. Lệnh start/stop và kiểm tra

```bash
# Chỉ start Grafana (dùng project/config có sẵn trên Ubuntu)
cd /home/deploy/ss13-bai-04
docker compose -p ss13-compose-monitoring -f docker-compose.yml -f docker-compose.migration.yml up -d --no-deps grafana

# Chỉ stop Grafana
docker compose -p ss13-compose-monitoring -f docker-compose.yml -f docker-compose.migration.yml stop grafana

# Start toàn stack (chỉ khi cần thiết)
docker compose -p ss13-compose-monitoring -f docker-compose.yml -f docker-compose.migration.yml up -d

# Logs / health
docker compose -p ss13-compose-monitoring -f docker-compose.yml -f docker-compose.migration.yml logs --tail=100 grafana
curl -fsS http://localhost:3000/api/health
```

## 18. SSH tunnel

```bash
# Grafana
ssh -N -o ExitOnForwardFailure=yes \
  -L 127.0.0.1:3000:127.0.0.1:3000 rikkei-deploy

# Prometheus (giữ nguyên từ Session 13)
ssh -N -o ExitOnForwardFailure=yes \
  -L 127.0.0.1:9090:127.0.0.1:9090 rikkei-deploy
```

Sau đó mở `http://localhost:3000` và `http://localhost:9090` trên máy vật lý.

## 19. Tài liệu liên quan

- [linux_commands.txt](homework/session_14/exercise_01/linux_commands.txt) — toàn bộ lệnh đã chạy, chia theo máy vật lý / Ubuntu / trong container.
- [docs/deployment.md](docs/deployment.md) — checklist triển khai và khắc phục sự cố.
- [scripts/verify.sh](scripts/verify.sh) — script kiểm tra nhanh health/target/query.

Trả lời trực tiếp câu hỏi "bẫy" của bài: khi Grafana chạy trong Docker, `localhost` trỏ tới network namespace của chính container Grafana; hostname `prometheus` được phân giải qua Docker internal DNS vì hai service cùng mạng Compose default. Vì vậy URL đúng là **`http://prometheus:9090`**. Grafana trực quan hóa/truy vấn metric, còn Prometheus thu thập/lưu trữ metric — Grafana không tự scrape.
