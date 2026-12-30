# Application Delivery

集中管理各應用程式的部署設定，並透過 GitOps 流程將設定同步至 Kubernetes。

本 Repository 管理的是「應用程式如何部署」，不是各應用程式的主要原始碼。應用程式原始碼仍保存在各自的 Repository。

> AI 助手在修改本 Repository 前，請先閱讀 [`AGENTS.md`](./AGENTS.md)。

---

## 快速開始

```bash
# 1. 在開發電腦：填寫設定 → 套用 → 推送
vi config/settings.env && ./scripts/configure.sh && ./scripts/validate.sh
git commit -am "configure production values" && git push

# 2. 在部署電腦（Ubuntu 24.04、x86-64）
git clone https://github.com/AnthonyFuFu/ApplicationDelivery.git && cd ApplicationDelivery
sudo ./scripts/install-server.sh --with-docker      # NFS 工具、/etc/hosts、K3s、Argo CD、Docker
for f in secrets/*.env.example; do cp -n "$f" "${f%.example}"; done
vi secrets/*.env && ./scripts/create-secrets.sh     # Secret 只存在叢集，不進 Git
kubectl apply -f bootstrap/root-application.yaml    # 之後一切由 Argo CD 依 Git 同步

# 3. Harbor 建好 Project 與 Robot Account 後，發布各應用程式
./scripts/release.sh holiday-dessert --commit
```

部署電腦重灌與 Ubuntu Server 安裝見 [`docs/server-install.md`](docs/server-install.md)；完整步驟、每一步的檢查方式與回復方式見 [`docs/bootstrap.md`](docs/bootstrap.md)；NAS 設定見 [`docs/nas.md`](docs/nas.md)；資料庫匯入與備份還原見 [`docs/database.md`](docs/database.md)。

---

## 目標架構

本平台管理不同類型的應用程式，包括：

- 部署在 GitHub Pages 的靜態前端。
- 提供 API 及後台管理頁面的後端應用程式。
- 前後端不分離的完整 Web 應用程式。
- 需要伺服器執行的 Next.js 應用程式。

預期架構：

```text
各應用程式的 GitHub Repository
        │
        ├─ GitHub Actions：測試、建置及發布
        │
        ├─ 靜態前端 ───────────────→ GitHub Pages
        │
        └─ 後端或伺服器應用程式
                   │
                   ├─ 建置 Docker Image
                   └─ 推送至 Harbor
                                │
                                ▼
              更新本 Repository 中的部署設定
                                │
                                ▼
                    Argo CD 監控本 Repository
                                │
                                ▼
                       Kubernetes / K3s
                                │
                                ├─ API 與後端服務
                                ├─ 後台管理頁面
                                └─ 完整 Web 應用程式
```

---

## 專案部署規劃

| 專案 | Repository | 技術與架構 | 部署方式 | 部署設定 |
|---|---|---|---|---|
| Chinese Artwork 前端 | [chinese-artwork](https://github.com/AnthonyFuFu/chinese-artwork) | Angular，前後端分離 | GitHub Pages（已部署） | 不在本 Repository |
| Chinese Artwork 後端 | [ChineseArtwork](https://github.com/AnthonyFuFu/ChineseArtwork) | .NET 10，提供 API 與後台管理頁面，SQL Server | Kubernetes | [`applications/chinese-artwork/backend`](applications/chinese-artwork/backend) |
| Holiday Dessert 前端 | [holiday-dessert](https://github.com/AnthonyFuFu/holiday-dessert) | Vue 3，前後端分離 | GitHub Pages（尚未設定部署） | 不在本 Repository |
| Holiday Dessert 後端 | [HolidayDessert](https://github.com/AnthonyFuFu/HolidayDessert) | Java 17 / Spring Boot 4，提供 API 與後台管理頁面，MySQL、Redis | Kubernetes | [`applications/holiday-dessert/backend`](applications/holiday-dessert/backend) |
| Stock Observation | [StockObservation](https://github.com/AnthonyFuFu/StockObservation) | Java 21 / Spring WebFlux，前後端不分離，PostgreSQL | Kubernetes | [`applications/stock-observation/application`](applications/stock-observation/application) |
| TransitVerse | [TransitVerse](https://github.com/AnthonyFuFu/TransitVerse) | Next.js 16，使用伺服器端 API（`/api/transit`） | 目前不部署到伺服器；GitHub Pages 有模擬資料版 | [`applications/transit-verse/application`](applications/transit-verse/application) |
| FabPulse 前端 | [fab-pulse](https://github.com/AnthonyFuFu/fab-pulse) | React 19，前後端分離 | Kubernetes | [`applications/fabpulse`](applications/fabpulse) |
| FabPulse 後端 | [FabPulse](https://github.com/AnthonyFuFu/FabPulse) | Java 21 / Spring Boot 4，PostgreSQL、MQTT | Kubernetes | [`applications/fabpulse`](applications/fabpulse) |
| FabPulse 設備模擬器 | [FabPulseSimulator](https://github.com/AnthonyFuFu/FabPulseSimulator) | Java 21 / Spring Boot 4，透過 MQTT 送出模擬事件 | Kubernetes | [`applications/fabpulse`](applications/fabpulse) |

所有 Repository 的預設分支皆為 `master`，本 Repository 也是：[AnthonyFuFu/ApplicationDelivery](https://github.com/AnthonyFuFu/ApplicationDelivery)。

TransitVerse 的 `/api/transit` 會在伺服器端使用 TDX 金鑰取得即時列車資料，無法靜態匯出，需要即時資料時只能部署在 Kubernetes。目前沒有部署，設定檔保留；要恢復時，把 `transit-verse.yaml` 加回 `clusters/production/applications/kustomization.yaml`，再執行 `./scripts/create-secrets.sh`。

### Image 與 Kubernetes 對照

| 應用程式 | 網址 | Harbor Image | Port | 資料庫（叢集內） | NAS 儲存 | Secret |
|---|---|---|---|---|---|---|
| chinese-artwork | `chinese-artwork.<DOMAIN>` | `chinese-artwork/chinese-artwork-backend` | 8080 | SQL Server 2022 Express `mssql:1433` | `chinese-artwork/data`：圖片、Data Protection 金鑰 | `chinese-artwork-db` |
| holiday-dessert | `holiday-dessert.<DOMAIN>` | `holiday-dessert/holiday-dessert-backend` | 8080 | MySQL 8.4 `mysql:3306`、Redis 7.4 `redis:6379` | `holiday-dessert/upload`：商品圖片 | `holiday-dessert-db`、`holiday-dessert-secrets` |
| stock-observation | `stock.<DOMAIN>`（`/` 導向 `/api/index.html`） | `stock-observation/stock-observation` | 8080 | PostgreSQL 17 `postgres:5432` | `stock-observation/videos`：影片 | `stock-observation-db`、`stock-observation-secrets` |
| transit-verse（目前不部署） | `transit.<DOMAIN>` | `transit-verse/transit-verse` | 3000 | — | — | `transit-verse-secrets` |
| fabpulse | `fabpulse.<DOMAIN>` | `fabpulse/fabpulse-{backend,frontend,simulator}` | 8080 | PostgreSQL 18 `postgres:5432`、Mosquitto 2.1 `mosquitto:1883` | — | `fabpulse-secrets` |
| Harbor（只限區網） | `harbor.<DOMAIN>` | — | — | Harbor 內建 | — | `harbor-admin`、`harbor-secret-key` |

每個應用程式使用獨立的 Namespace（與應用程式同名）。四個資料庫每天備份到 NAS 的 `backups/<應用程式>/`，保留 14 天。

以上是目前的部署規劃。若專案架構或部署方式改變，請同步更新本文件及相關部署設定。

### 前端與 API 的連線

部署在 GitHub Pages 的前端，會由使用者的瀏覽器直接呼叫部署在伺服器上的 API。因此：

- API 必須能從網際網路連線。
- API 必須使用 HTTPS。
- 後端必須依實際前端網址設定 CORS。
- CORS 不是身分驗證或授權機制。
- 前端程式碼及瀏覽器可下載的設定檔都視為公開，不得放入密碼、Token 或其他機密資料。
- 若家中網路使用 CGNAT，或沒有可由外部連線的公網 IP，須先規劃外部連線方式。

---

## 網域與流量

正式網域填在 `config/settings.env` 的 `DOMAIN`，由 `scripts/configure.sh` 寫入各設定檔。以下使用 `example.com` 作為範例：

```text
www.example.com                    → GitHub Pages 前端
chinese-artwork.example.com        → Chinese Artwork .NET API
holiday-dessert.example.com        → Holiday Dessert Spring Boot API
stock.example.com                  → Stock Observation
transit.example.com                → TransitVerse（目前不部署）
```

使用者存取家中伺服器的流量預期如下：

```text
瀏覽器
  ↓
DNS
  ↓
路由器 TCP 80 / 443
  ↓
K3s 內建 Traefik（Ingress，憑證由 cert-manager 自動申請 Let's Encrypt）
  ↓
依照子網域轉送至 Kubernetes Service
  ↓
應用程式 Pod
```

所有服務共用同一個入口（TCP 80 / 443），由 Traefik 依子網域轉送，應用程式不需要各自開放外部連接埠。
Harbor 以 Traefik `ipAllowList` 限制只有區網（`LAN_CIDR`）可以連線；Argo CD、Grafana、資料庫沒有 Ingress，只能以 `kubectl port-forward` 存取。

部署電腦本身會在 `/etc/hosts` 把各子網域指向自己的區網 IP（`install-server.sh` 設定），因此推送與拉取 Image 不必繞到公網。

正式啟用前，需確認：

- 網域 DNS 設定。
- 家中網路是否有可由外部連線的公網 IP（CGNAT 時連接埠轉送無效）。
- 路由器已轉送 TCP 80 / 443 到部署電腦。
- API 的身分驗證及授權設定（CORS 已允許 `FRONTEND_ORIGINS`，但 CORS 不是驗證機制）。

---

## CI/CD 流程

### GitHub Pages 前端

適用於已確認可靜態部署的 Angular、Vue 或其他前端：

```text
前端程式碼推送至 GitHub
        ↓
GitHub Actions 執行測試與建置
        ↓
部署靜態網站至 GitHub Pages
```

GitHub Pages 前端不需要建置 Docker Image，也不需要透過 Argo CD 部署到 Kubernetes。

### Kubernetes 應用程式

適用於後端、同時提供後台與 API 的應用程式，以及需要伺服器執行的 Web 應用程式：

```text
應用程式程式碼推送至 GitHub
        ↓
GitHub Actions 執行測試
        ↓
建置 Docker Image
        ↓
推送 Image 至 Harbor
        ↓
更新本 Repository 中的 Image 版本
        ↓
透過 Pull Request 審查部署設定
        ↓
Argo CD 偵測 Git 變更並同步設定
        ↓
Kubernetes 從 Harbor 拉取 Image 並更新應用程式
```

### 工具責任

| 工具 | 責任 |
|---|---|
| GitHub | 管理應用程式原始碼與部署設定的版本 |
| GitHub Actions | 執行測試、建置及發布 |
| GitHub Pages | 託管適合靜態部署的前端 |
| Harbor | 保存 Kubernetes 使用的 Docker Images |
| Argo CD | 根據 Git 中的部署設定同步 Kubernetes |
| Kubernetes / K3s | 執行後端與伺服器應用程式 |
| Gateway / Ingress | 將外部網域流量轉送至叢集內的服務 |
| NAS | 儲存圖片、檔案及備份 |

正式部署的 Image 使用各應用程式 Repository CI 建立的版本 tag（例如 `1.0.5`），與該 Repository 的 Git tag 一致。不使用 commit SHA 或 `latest` 作為正式環境的 Image Tag。

---

## Repository 目錄

部署設定依照應用程式分類，而不是只依照 Java、.NET 等程式語言分類。

```text
ApplicationDelivery/
├── AGENTS.md
├── README.md
├── config/
│   ├── settings.env            # ★ 唯一需要填寫的非機密設定：網域、NAS、區網、信箱
│   └── applied.env             # configure.sh 自動維護，記錄目前寫入設定檔的值
├── secrets/                    # *.env.example 範本；填好的 *.env 不進 Git
├── scripts/
│   ├── configure.sh            # 把 settings.env 套用到所有設定檔
│   ├── install-server.sh       # 在部署電腦安裝 nfs-common、K3s、Argo CD、Docker
│   ├── create-secrets.sh       # 依 secrets/*.env 建立所有 Kubernetes Secret
│   ├── release.sh              # 建置 Image → 推送 Harbor → 更新 Image tag
│   └── validate.sh             # 本機與 CI 共用的檢查腳本
├── infrastructure/k3s/         # K3s 與內建 Traefik 的設定（install-server.sh 放入）
├── .github/workflows/
│   └── validate.yml            # 檢查所有設定能建置並符合 Kubernetes schema
├── bootstrap/
│   └── root-application.yaml   # 手動套用一次，之後由 Argo CD 管理其他資源
├── clusters/
│   └── production/             # AppProject 與各 Argo CD Application
├── platform/
│   ├── cert-manager/           # cert-manager Helm values、ClusterIssuer
│   ├── storage/                # NAS 的 NFS PersistentVolume
│   ├── harbor/                 # Harbor Helm values、只限區網的 Middleware
│   ├── gateway/                # K3s 內建 Traefik 的說明
│   └── monitoring/             # kube-prometheus-stack Helm values
├── applications/
│   ├── chinese-artwork/
│   │   ├── backend/{base,production}/
│   │   └── database/           # SQL Server + 每日備份到 NAS
│   ├── holiday-dessert/
│   │   ├── backend/{base,production}/
│   │   └── database/           # MySQL、Redis + 每日備份到 NAS
│   ├── stock-observation/
│   │   ├── application/
│   │   │   ├── base/
│   │   │   ├── components/mediamtx/   # 直播用 MediaMTX sidecar
│   │   │   └── production/
│   │   └── database/           # PostgreSQL + 每日備份到 NAS
│   ├── transit-verse/
│   │   └── application/{base,production}/
│   └── fabpulse/
│       ├── {backend,frontend,simulator,mqtt}/
│       ├── database/           # PostgreSQL + 每日備份到 NAS
│       ├── production/         # 上面全部元件，加上網址與網路限制
│       └── local/              # 本機 Docker Compose，不由 Argo CD 部署
├── templates/github-actions/
│   └── harbor-release.yml      # 給應用程式 Repository 使用的發布範本
└── docs/
    ├── server-install.md       # 部署電腦重灌、安裝 Ubuntu Server
    ├── bootstrap.md            # 首次部署完整步驟、驗證與回復
    ├── nas.md                  # NAS 資料夾、NFS 權限
    └── database.md             # 資料庫匯入、備份與還原
```

目錄用途：

- `applications/`：各應用程式的部署設定。
- `backend/`：有獨立前端與後端時，存放後端的 Kubernetes 設定。
- `application/`：整個應用程式作為一個單位部署時，存放其 Kubernetes 設定。
- `base/`：應用程式共用的基礎設定。
- `production/`：正式環境的設定或差異。
- `local/`：本機開發用的 Docker Compose，不由 Argo CD 部署。
- `platform/`：供多個應用程式共用的平台服務。
- `clusters/production/`：正式叢集的組裝或叢集層設定。
- `bootstrap/`：建立 Argo CD 管理關係所需的初始設定。
- `database/`：該應用程式專用的資料庫，由 `production/kustomization.yaml` 引用。
- `secret.example.yaml`：說明需要哪些 Secret key，**不會被套用**；真實 Secret 由 `scripts/create-secrets.sh` 依 `secrets/*.env` 在叢集中建立。
- `templates/`：放在各應用程式 Repository 使用的範本，本 Repository 不會執行。

部署在 GitHub Pages 的前端不需要在本 Repository 中建立 Kubernetes Deployment。前端的 GitHub Actions 工作流程應留在前端自己的 Repository。

---

## 資料與儲存規劃

| 資料 | 存放位置 | 說明 |
|------|---------|------|
| 圖片、影片 | NAS（NFS 靜態 PV，`ReadWriteMany`、`Retain`） | 應用程式更新時新舊 Pod 可同時掛載，使用 RollingUpdate |
| 資料庫 | 部署電腦本機磁碟（`local-path`） | 不放在 NFS，避免損壞與效能問題 |
| 資料庫備份 | NAS `backups/<應用程式>/` | 每日 CronJob，保留 14 天 |
| Harbor Image | 部署電腦本機磁碟（`local-path`，30Gi） | 部署電腦只有 238 GB；Harbor 每天只留每個專案最近推送的 5 版，每週日 GC（設定在 Harbor 介面，重裝要重設）；本機 Docker 由 `scripts/docker-cleanup.sh` 每天清理 |

- NAS 的資料夾結構與權限見 [`docs/nas.md`](docs/nas.md)。
- 匯入既有資料、手動備份與還原見 [`docs/database.md`](docs/database.md)。
- 只有備份檔存在不代表能還原，部署完成後應實際做一次還原演練。
- 不要將 NAS 管理介面或檔案分享服務直接公開到網際網路。

---

## 安全原則

- 不得將密碼、Token、私鑰、真實 kubeconfig 或資料庫連線密碼提交到 Git。
- 不得把 Harbor 憑證或 NAS 帳號密碼寫入公開前端。
- Argo CD、Harbor、Kubernetes API、資料庫及 NAS 管理介面應限制存取來源。
- 對外服務應使用 HTTPS，並設定適當的身分驗證與授權。
- 對外連線原則上只開放 Gateway / Ingress 必要的 TCP 80 和 443。
- GitHub Actions 應只取得完成建置與發布所需的最小權限。
- 若使用 self-hosted runner，應限制可執行它的 Repository 與工作流程。
- 發現機密資料已提交時，應立即撤銷或輪替該憑證，不能只刪除 Git 中的檔案。

---

## 架構限制

目前規劃是一台自有伺服器執行 Kubernetes / K3s 及多個服務，屬於單機架構：

- 伺服器故障時，部署在該伺服器上的服務可能全部中斷。
- 家中停電、網路或路由器故障可能造成服務無法從外部連線。
- 單機 K3s 不代表具備多節點高可用能力。
- NAS 備份不代表已具備完整災難復原能力。
- 此架構提供自動化部署與版本管理，但不應描述為高可用架構。

---

## 建議實作順序

1. 確認伺服器、網域、DNS、公網 IP 與 NAS 的基本條件。
2. 確認各專案的部署型態及預計使用的子網域。
3. 完成一個後端的 Docker 建置與 Harbor 推送流程。
4. 在 Kubernetes 部署第一個應用程式。
5. 安裝及設定 Argo CD，驗證 Git 變更可以觸發部署。
6. 將 Gateway / Ingress、DNS 與 HTTPS 設定完成。
7. 完成 GitHub Pages 前端與外部 API 的 HTTPS、CORS 及驗證設定。
8. 逐一加入其他應用程式。
9. 完成 NAS、資料庫備份與還原測試。
10. 加入監控及告警。

---

## 應用程式 Repository 需配合調整

下列項目在應用程式自己的 Repository。標示「已修改」的項目已在本機的應用程式 Repository 中完成，但**尚未 commit / push**，需要在各 Repository 確認後提交。

| Repository | 調整 | 狀態 |
|---|---|---|
| ChineseArtwork | 新增 `Dockerfile`、`.dockerignore` | 已修改 |
| ChineseArtwork | `Program.cs`：加入 `app.UseAuthentication()`、註冊 `IImageService`、CORS（`Cors__AllowedOrigins`，逗號分隔）、連線字串名稱改為 `ChineseArtwork` | 已修改（.NET 8 編譯通過） |
| HolidayDessert | 重寫 `Dockerfile`（安裝 Tesseract、非 root） | 已修改 |
| HolidayDessert | CORS 與 WebSocket 允許來源可由 `APP_CORS_ALLOWEDORIGINS` 追加 | 已修改（編譯通過） |
| stock-observation | 重寫 `Dockerfile`（非 root、Java 21） | 已修改 |
| TransitVerse | 新增 `Dockerfile`，`next.config.ts` 加上 `output: "standalone"` | 已修改（建置與啟動測試通過） |
| stock-observation | 從 `application.yml` 移除 Finnhub 金鑰並到 Finnhub 重新產生 | **待處理**：金鑰已公開 |
| stock-observation | 瀏覽器推流改由後端轉送（沿用 HTTPS 與登入身分），不再連到 `http://…:8889` | 已修改 |
| HolidayDessert | `application.yml` 的 `spring.profiles.active: mac` 改為不預設 | 待處理（部署時已由環境變數覆蓋） |
| HolidayDessert | Google OAuth 登入後導回 `localhost:8081`（`SecurityConfig`） | 待處理（使用 Google 登入前） |
| chinese-artwork（前端） | 正式環境 `baseUrl` 改為 `https://chinese-artwork.<DOMAIN>` | 待處理 |
| holiday-dessert（前端） | 新增 GitHub Pages 部署，`BACKEND_URL` 改用環境變數 | 待處理 |
| 全部 Java 應用程式 | 加入 Spring Boot Actuator | 建議：可改用 HTTP 健康檢查與 Prometheus 指標 |

---

## 尚待確認的設定

必須由你填寫（`config/settings.env`、`secrets/*.env`）：

- 正式網域 `DOMAIN`、Let's Encrypt 信箱 `ACME_EMAIL`。
- NAS 位址 `NAS_SERVER`、共享路徑 `NAS_EXPORT_ROOT`；部署電腦區網 IP `SERVER_LAN_IP`、區網網段 `LAN_CIDR`。
- 所有密碼與金鑰（`secrets/*.env`）。

仍需確認：

- 部署電腦的作業系統與規格。腳本假設 Ubuntu 24.04、x86-64；requests / limits 為初始估計值，建議記憶體 16 GB 以上（目前部署電腦：i3-9100F 4 核、16 GB、238 GB NVMe）。
- 是否具有公網 IP，或是否使用 CGNAT。
- HolidayDessert 使用的 OpenSearch、Kafka 是否需要部署（目前 `OPENSEARCH_IP` 為 `REPLACE_ME`）。
- 是否改由 GitHub Actions 發布 Image（需要能連到區網內 Harbor 的 self-hosted runner）；目前以 `scripts/release.sh` 在部署電腦手動發布。
- 機密資料管理方式；目前以 `create-secrets.sh` 手動建立，日後可評估 SOPS + age 或 Sealed Secrets。

已確認的項目：

- Gateway / Ingress：K3s 內建 Traefik，各服務以子網域區分（見 [`platform/gateway/README.md`](platform/gateway/README.md)）。
- HTTPS：cert-manager + Let's Encrypt（HTTP-01）。
- NAS：NFS 靜態 PersistentVolume；資料庫放本機磁碟並每日備份到 NAS。
- 資料庫：各應用程式在自己的 Namespace 執行專用資料庫。
- TransitVerse：需要 Next.js Server；目前不部署到伺服器。
- 設定工具：應用程式使用 Kustomize；平台元件使用 Argo CD 引用 Helm Chart。
- 版本：K3s v1.37.4+k3s1、Argo CD v3.6.7、cert-manager v1.21.3、Harbor Chart 1.20.0、kube-prometheus-stack 96.9.2。
