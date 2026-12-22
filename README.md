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

| 專案 | 技術與架構 | 預計部署方式 |
|---|---|---|
| Chinese Artwork 前端 | Angular，前後端分離 | GitHub Pages |
| Chinese Artwork 後端 | .NET，提供 API 與後台管理頁面 | Kubernetes |
| Holiday Dessert 前端 | Vue，前後端分離 | GitHub Pages |
| Holiday Dessert 後端 | Java / Spring Boot，提供 API 與後台管理頁面 | Kubernetes |
| Stock Observation | Java / Spring WebFlux，前後端不分離 | Kubernetes |
| TransitVerse | Next.js | 預設規劃部署於 Kubernetes；確認可靜態匯出後，再評估 GitHub Pages |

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
├── bootstrap/
│   └── root-application.yaml
├── clusters/
│   └── production/
├── platform/
│   ├── cert-manager/
│   ├── gateway/
│   └── monitoring/
└── applications/
    ├── chinese-artwork/
    │   └── backend/
    │       ├── base/
    │       └── production/
    ├── holiday-dessert/
    │   └── backend/
    │       ├── base/
    │       └── production/
    ├── stock-observation/
    │   └── application/
    │       ├── base/
    │       └── production/
    └── transit-verse/
        └── application/
            ├── base/
            └── production/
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

## 尚待確認的設定

下列項目尚未在本文件中填入正式值：

- 正式網域及各應用程式子網域。
- 伺服器作業系統、CPU、記憶體與磁碟規格。
- 是否具有公網 IP，或是否使用 CGNAT。
- Kubernetes 使用的 Gateway / Ingress Controller。
- Harbor 的網址及 Runner 連線方式。
- NAS 使用的共享協定與 Kubernetes 掛載方式。
- 機密資料管理方式。
- 各應用程式的正式 Image 名稱、Namespace 及資源需求。
- TransitVerse 是否使用必須由 Next.js Server 執行的功能。
- Helm Chart 範例

在上述設定確認前，範例中的網域、Image、Namespace 與其他 placeholder 不可視為正式設定。
