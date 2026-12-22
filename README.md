# Application Delivery

集中管理各應用程式的部署設定，並透過 GitOps 流程將設定同步至 Kubernetes。

本 Repository 管理的是「應用程式如何部署」，不是各應用程式的主要原始碼。應用程式原始碼仍保存在各自的 Repository。

> AI 助手在修改本 Repository 前，請先閱讀 [`AGENTS.md`](./AGENTS.md)。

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
| Chinese Artwork 前端 | [chinese_artwork_angular](https://github.com/AnthonyFuFu/chinese_artwork_angular) | Angular，前後端分離 | GitHub Pages（已部署） | 不在本 Repository |
| Chinese Artwork 後端 | [chineseArtwork](https://github.com/AnthonyFuFu/chineseArtwork) | .NET 8，提供 API 與後台管理頁面，SQL Server | Kubernetes | [`applications/chinese-artwork/backend`](applications/chinese-artwork/backend) |
| Holiday Dessert 前端 | [holiday_dessert_vue](https://github.com/AnthonyFuFu/holiday_dessert_vue) | Vue 3，前後端分離 | GitHub Pages（尚未設定部署） | 不在本 Repository |
| Holiday Dessert 後端 | [holidayDessert](https://github.com/AnthonyFuFu/holidayDessert) | Java 17 / Spring Boot 3，提供 API 與後台管理頁面，MySQL、Redis | Kubernetes | [`applications/holiday-dessert/backend`](applications/holiday-dessert/backend) |
| Stock Observation | [stock-observation](https://github.com/AnthonyFuFu/stock-observation) | Java 21 / Spring WebFlux，前後端不分離，PostgreSQL | Kubernetes | [`applications/stock-observation/application`](applications/stock-observation/application) |
| TransitVerse | [TransitVerse](https://github.com/AnthonyFuFu/TransitVerse) | Next.js 16，使用伺服器端 API（`/api/transit`） | Kubernetes | [`applications/transit-verse/application`](applications/transit-verse/application) |

所有 Repository 的預設分支皆為 `master`，本 Repository 也是：[AnthonyFuFu/ApplicationDelivery](https://github.com/AnthonyFuFu/ApplicationDelivery)。

TransitVerse 的 `/api/transit` 會在伺服器端使用 TDX 金鑰取得即時列車資料，無法靜態匯出，因此確定部署在 Kubernetes。

### Image 與 Kubernetes 對照

| 應用程式 | Harbor Image（`harbor.example.com` 待替換） | Namespace | Port | 機密資料 Secret | 持久儲存 |
|---|---|---|---|---|---|
| chinese-artwork | `chinese-artwork/chinese-artwork-backend` | `chinese-artwork` | 8080 | `chinese-artwork-secrets` | `chinese-artwork-data`：上傳圖片、Data Protection 金鑰 |
| holiday-dessert | `holiday-dessert/holiday-dessert-backend` | `holiday-dessert` | 8080（context path `/holidayDessert`） | `holiday-dessert-secrets` | `holiday-dessert-upload`：後台上傳檔案 |
| stock-observation | `stock-observation/stock-observation` | `stock-observation` | 8080（base path `/api`） | `stock-observation-secrets` | `stock-observation-videos`：上傳影片 |
| transit-verse | `transit-verse/transit-verse` | `transit-verse` | 3000 | `transit-verse-secrets` | 無 |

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

正式網域尚待設定。以下使用 `example.com` 作為範例，請勿直接當成正式網域：

```text
www.example.com                    → GitHub Pages 前端
chinese-artwork-api.example.com    → Chinese Artwork .NET API
holiday-dessert-api.example.com    → Holiday Dessert Spring Boot API
stock.example.com                  → Stock Observation
transit.example.com                → TransitVerse
```

使用者存取家中伺服器的流量預期如下：

```text
瀏覽器
  ↓
DNS
  ↓
路由器 TCP 80 / 443
  ↓
Kubernetes Gateway / Ingress
  ↓
依照網域轉送至 Kubernetes Service
  ↓
應用程式 Pod
```

外部流量預計透過 Gateway / Ingress 依照網域轉送至不同應用程式。應用程式本身不需要各自開放不同的外部連接埠。

正式啟用前，需確認：

- 網域 DNS 設定。
- 家中網路是否有可由外部連線的公網 IP。
- 路由器是否能設定所需的連接埠轉送。
- Gateway / Ingress Controller 是否已安裝並正常運作。
- HTTPS 憑證及更新方式。
- API 的 CORS、身分驗證及授權設定。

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

正式部署的 Image 應使用可追蹤的版本，例如 Git commit SHA 或版本號。不要只使用 `latest` 作為正式環境的 Image Tag。

---

## Repository 目錄

部署設定依照應用程式分類，而不是只依照 Java、.NET 等程式語言分類。

```text
ApplicationDelivery/
├── AGENTS.md
├── README.md
├── .github/workflows/
│   └── validate.yml            # 檢查所有設定能建置並符合 Kubernetes schema
├── bootstrap/
│   └── root-application.yaml   # 手動套用一次，之後由 Argo CD 管理其他資源
├── clusters/
│   └── production/             # AppProject 與各 Argo CD Application
├── platform/
│   ├── cert-manager/           # cert-manager Helm values、ClusterIssuer
│   ├── gateway/                # K3s 內建 Traefik 的說明
│   └── monitoring/             # kube-prometheus-stack Helm values
├── applications/
│   ├── chinese-artwork/
│   │   └── backend/
│   │       ├── base/
│   │       └── production/
│   ├── holiday-dessert/
│   │   └── backend/
│   │       ├── base/
│   │       └── production/
│   ├── stock-observation/
│   │   └── application/
│   │       ├── base/
│   │       ├── components/mediamtx/   # 選用：直播用 MediaMTX sidecar
│   │       └── production/
│   └── transit-verse/
│       └── application/
│           ├── base/
│           └── production/
├── templates/github-actions/
│   └── harbor-release.yml      # 給應用程式 Repository 使用的發布範本
├── scripts/
│   └── validate.sh             # 本機與 CI 共用的檢查腳本
└── docs/
    └── bootstrap.md            # 首次部署步驟、建立 Secret、驗證與回復
```

目錄用途：

- `applications/`：各應用程式的部署設定。
- `backend/`：有獨立前端與後端時，存放後端的 Kubernetes 設定。
- `application/`：整個應用程式作為一個單位部署時，存放其 Kubernetes 設定。
- `base/`：應用程式共用的基礎設定。
- `production/`：正式環境的設定或差異。
- `platform/`：供多個應用程式共用的平台服務。
- `clusters/production/`：正式叢集的組裝或叢集層設定。
- `bootstrap/`：建立 Argo CD 管理關係所需的初始設定。
- `secret.example.yaml`：機密資料範例，**不會被套用**，真實 Secret 依 [`docs/bootstrap.md`](docs/bootstrap.md) 在叢集中建立。
- `templates/`：放在各應用程式 Repository 使用的範本，本 Repository 不會執行。

部署在 GitHub Pages 的前端不需要在本 Repository 中建立 Kubernetes Deployment。前端的 GitHub Actions 工作流程應留在前端自己的 Repository。

---

## 資料與儲存規劃

### NAS

NAS 預計用於存放：

- 應用程式使用的圖片與檔案。
- 資料庫及其他重要資料的備份。

Kubernetes 存取 NAS 的方式、網路路徑及權限尚待確認。不要將 NAS 管理介面或檔案分享服務直接公開到網際網路。

### 資料庫

資料庫預計放在伺服器本機 SSD，並規劃定期備份至 NAS。

備份流程完成後，應實際測試還原。只有備份檔案存在，並不代表已確認可以成功還原。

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

## 開始部署前

- 首次部署步驟：[`docs/bootstrap.md`](docs/bootstrap.md)
- 應用程式的發布流程範本：[`templates/github-actions/harbor-release.yml`](templates/github-actions/harbor-release.yml)
- 本機檢查設定：`./scripts/validate.sh`（需要 `kustomize` 與 `kubeconform`）

---

## 應用程式 Repository 需配合調整

下列項目在應用程式自己的 Repository，本 Repository 無法代替完成：

| Repository | 需要調整 | 原因 |
|---|---|---|
| chineseArtwork | 新增 `Dockerfile` | 目前沒有 Dockerfile，無法建置 Image |
| chineseArtwork | `Program.cs` 加入 `app.UseAuthentication()` | 缺少這行時 Cookie 登入不會生效，後台頁面會一直導回登入頁 |
| chineseArtwork | 加入 CORS 設定 | Angular 前端（`https://anthonyfufu.github.io`）跨網域呼叫 API 需要 |
| chineseArtwork | 註冊 `IImageService` | 未註冊時 `/api/image/upload` 會失敗 |
| chinese_artwork_angular | 新增正式環境的 `environment` 設定 | 目前 `baseUrl` 寫死 `http://localhost:8080` |
| holidayDessert | `AllowedOrigin` 改為從設定讀取 | CORS 與 WebSocket 來源寫死 `localhost:8080`、`localhost:8081`，需加入 `https://anthonyfufu.github.io` |
| holidayDessert | `application.yml` 的 `spring.profiles.active: mac` 改為不預設 | 部署時雖可由環境變數覆蓋，但預設指向個人開發機容易出錯 |
| holidayDessert | Dockerfile 安裝 Tesseract | OCR 功能需要原生函式庫與 `tessdata`，目前 Alpine Image 沒有 |
| holiday_dessert_vue | 新增 GitHub Pages 部署，`BACKEND_URL` 改用環境變數 | 目前 CI 只上傳建置產物；API 位址寫死 `localhost:8080` |
| stock-observation | 從 `application.yml` 移除 Finnhub 金鑰並重新產生 | 金鑰已提交到公開 Repository；改由 Secret 提供 |
| stock-observation | CI 由推送 GHCR 改為推送 Harbor | 目前推送至 `ghcr.io` |
| TransitVerse | 新增 `Dockerfile`，`next.config.ts` 加上 `output: "standalone"` | 目前沒有 Dockerfile；standalone 輸出可大幅縮小 Image |
| 全部 Java 應用程式 | 加入 Spring Boot Actuator | 目前健康檢查只能用 TCP；有 Actuator 後可改用 HTTP health 與 Prometheus 指標 |

---

## 尚待確認的設定

下列項目尚未填入正式值，目前以 placeholder 表示：

- 正式網域及各應用程式子網域（目前為 `*.example.com`）。
- Let's Encrypt 通知信箱（`REPLACE_WITH_YOUR_EMAIL`）。
- Harbor 網址（目前為 `harbor.example.com`）及 GitHub Actions Runner 連線方式。
- 伺服器作業系統、CPU、記憶體與磁碟規格；目前的 requests / limits 為初始估計值。
- 是否具有公網 IP，或是否使用 CGNAT。
- MySQL、Redis、PostgreSQL、SQL Server 的部署位置（`REPLACE_ME_DB_HOST` 等）。
- NAS 使用的共享協定與 Kubernetes 掛載方式；目前 PVC 使用 `local-path`。
- 機密資料管理方式；目前以手動建立 Secret 為主。
- stock-observation 直播功能是否啟用，以及 RTMP / WebRTC 的對外方式。

已確認的項目：

- Gateway / Ingress：使用 K3s 內建 Traefik（見 [`platform/gateway/README.md`](platform/gateway/README.md)）。
- TransitVerse：需要 Next.js Server，部署在 Kubernetes。
- 設定工具：應用程式使用 Kustomize；平台元件使用 Argo CD 引用 Helm Chart。

在上述設定確認前，範例中的網域、Image 與其他 placeholder 不可視為正式設定。
