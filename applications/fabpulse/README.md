# FabPulse 部署設定

模擬智慧工廠的設備監控平台，原始碼分成三個專案：

- 後端：[FabPulse](https://github.com/AnthonyFuFu/FabPulse)
- 設備模擬器：[FabPulseSimulator](https://github.com/AnthonyFuFu/FabPulseSimulator)
- 前端：[fab-pulse](https://github.com/AnthonyFuFu/fab-pulse)

| 資料夾 | 內容 |
|---|---|
| `backend/`、`frontend/`、`simulator/` | 三個應用程式，各自的 Image 版本寫在自己的 `kustomization.yaml` |
| `database/` | PostgreSQL 與每日備份 |
| `mqtt/` | Mosquitto，需要帳號密碼 |
| `production/` | 網址、HTTPS、網路限制，並引用上面全部元件；Argo CD 同步這個資料夾 |
| `local/` | 本機 Docker Compose，不由 Argo CD 部署 |

## Kubernetes

網址是 `https://fabpulse.<DOMAIN>`。展示用的網站，資料都是模擬的，所有操作都對外開放。還沒有登入功能，所以限制每個 IP 修改資料的頻率（平均每分鐘 30 次）。

要做這些操作的電腦，必須在 hosts 檔加上 `<SERVER_LAN_IP> fabpulse.<DOMAIN>`。否則連線會經過路由器繞回來，來源變成家中的公網 IP，會被當成外部連線而拒絕（403）。資料庫、Broker 與模擬器只接受同一個 Namespace 的連線，網頁的「模擬」頁由前端轉送到模擬器。

發布新版本，三個應用程式各自發布：

```bash
./scripts/release.sh fabpulse-backend 1.0.N
```

資料表由 `fabpulse.sql` 建立，見 [docs/database.md](../../docs/database.md)。

觸發模擬情境（停機、失聯等）最簡單的方法是網站的「模擬」頁。也可以用指令，另開一個終端機保持連線：

```bash
kubectl -n fabpulse port-forward deploy/simulator 8090:8090
curl -X POST "http://localhost:8090/api/v1/scenarios/equipment-down?equipmentId=CMP-01"
curl -X POST http://localhost:8090/api/v1/scenarios/normal-operation
```

## 本機啟動

四個專案要放在同一個資料夾：

```text
projects/
├── ApplicationDelivery/
├── FabPulse/
├── FabPulseSimulator/
└── fab-pulse/
```

以下指令在 `ApplicationDelivery` 執行。

只啟動資料庫與 MQTT Broker，後端與模擬器用 STS 執行時使用；後端的環境要選 `docker`：

```bash
docker compose -f applications/fabpulse/local/docker-compose.yml up -d
```

啟動全部，包含後端、模擬器與前端：

```bash
docker compose -f applications/fabpulse/local/docker-compose.yml --profile app up -d --build
```

加上監控（Prometheus 與 Grafana），可以和上面任一種一起使用：

```bash
docker compose -f applications/fabpulse/local/docker-compose.yml --profile monitoring up -d
```

資料庫第一次啟動時會自動執行 `FabPulse/fabpulse.sql`，建立資料表與假資料。

停止時把 `up -d` 之後的部分換成 `down`，前面的 `--profile` 要和啟動時相同；加上 `-v` 會一併刪除資料庫與監控的內容。

| 服務 | 位址 |
|---|---|
| 前端 | http://localhost:8088 |
| 模擬器 | http://localhost:8090/api/v1/scenarios |
| PostgreSQL | `localhost:5433` |
| MQTT Broker | `localhost:1883` |
| Grafana 儀表板 | http://localhost:3030 ，不需要登入 |
| Prometheus | http://localhost:9090 |

Prometheus 會同時找容器裡的後端與這台電腦上用 STS 執行的後端（8080），沒有使用的那一個顯示 DOWN 屬於正常。

儀表板在 [platform/monitoring/dashboards/fabpulse.json](../../platform/monitoring/dashboards/fabpulse.json)，本機與正式環境共用。在 Grafana 畫面上的修改不會保存，要改就改這個檔案。

原始碼的資料夾名稱或位置不同時，用環境變數 `FABPULSE_BACKEND_DIR`、`FABPULSE_SIMULATOR_DIR`、`FABPULSE_FRONTEND_DIR` 指定完整路徑。Linux 會區分大小寫。
