# FabPulse 部署設定

模擬智慧工廠的設備監控平台，原始碼分成三個專案：

- 後端：[FabPulse](https://github.com/AnthonyFuFu/FabPulse)
- 設備模擬器：[FabPulseSimulator](https://github.com/AnthonyFuFu/FabPulseSimulator)
- 前端：[fab-pulse](https://github.com/AnthonyFuFu/fab-pulse)

目前只有本機開發環境 `local/`，Argo CD 不會部署這個資料夾。Kubernetes 設定在 Milestone 6 加入。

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

儀表板在 `monitoring/dashboards/fabpulse.json`。在 Grafana 畫面上的修改不會保存，要改就改這個檔案。

原始碼的資料夾名稱或位置不同時，用環境變數 `FABPULSE_BACKEND_DIR`、`FABPULSE_SIMULATOR_DIR`、`FABPULSE_FRONTEND_DIR` 指定完整路徑。Linux 會區分大小寫。
