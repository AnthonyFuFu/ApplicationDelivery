# Application Delivery — AI 開發指引

## 1. 專案目的

本 Repository 專門管理各應用程式的部署設定與交付流程，不存放各應用程式的主要原始碼。

此平台管理多種不同架構的專案，包括：

- 前後端分離專案。
- 後端同時提供管理頁面與 API 的專案。
- 前後端不分離的完整網站。
- Next.js 專案。
- Angular、Vue 等靜態前端。

預期使用的工具：

- GitHub：管理各應用程式的原始碼。
- GitHub Actions：執行 CI、建置、測試及發布。
- GitHub Pages：託管適合靜態部署的前端。
- Harbor：保存需要在伺服器執行的 Docker Images。
- Kubernetes / K3s：執行後端及需要伺服器執行的應用程式。
- Argo CD：追蹤本 Repository 的部署設定並同步至 Kubernetes。
- NAS：存放圖片、檔案及備份。

本系統目前預期部署在一台自有伺服器上。這是單機部署，不應描述為高可用或多節點容錯架構。

---

## 2. AI 助手的工作原則

在修改或新增檔案前，請遵守以下原則：

1. 先檢查 Repository 現有檔案、資料夾結構及命名方式。
2. 優先沿用已經採用的工具、版本與設計，不要無故替換技術。
3. 以「應用程式／產品」分類部署設定，不要只按 Java、.NET、Node.js 等程式語言分類。
4. 不要假設每個前端都部署在 Kubernetes。
5. 不要假設每個後端都只有 API；有些後端也提供管理頁面。
6. 若缺少必要資訊，列出假設和待確認事項；不要自行編造正式網域、密碼、Token、IP 位址或憑證。
7. 不要將真實機密資料提交、輸出或寫入 Repository。
8. Kubernetes 資源有變更時，說明會新增、修改或刪除哪些資源。
9. 可能造成服務中斷或資料遺失的操作，必須先說明影響、檢查方式及回復方式。
10. 不要假裝命令已經在使用者的環境執行。
11. 標示哪些值是範例，哪些值必須由使用者確認。
12. 重大部署變更建議透過 Pull Request 審查後再套用。

---

## 3. 部署架構與責任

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
              更新 ApplicationDelivery 中的 Image 版本
                                │
                                ▼
                    Argo CD 監控本 Repository
                                │
                                ▼
                       Kubernetes / K3s
                                │
                                ├─ .NET 後端與管理頁面
                                ├─ Java / Spring 應用程式
                                └─ Next.js 伺服器應用程式
```

元件責任：

| 元件 | 責任 |
|---|---|
| 應用程式 Repository | 存放該應用程式的原始碼、測試、Dockerfile 及 CI 工作流程 |
| GitHub Actions | 執行測試、建置、靜態網站發布及 Docker Image 發布 |
| GitHub Pages | 託管適合靜態部署的前端 |
| Harbor | 保存需要在伺服器執行的 Docker Images |
| ApplicationDelivery Repository | 保存各應用程式的 Kubernetes、Argo CD、路由及部署設定 |
| Argo CD | 監控部署設定並同步 Kubernetes 狀態 |
| Kubernetes / K3s | 執行後端及需要伺服器執行的應用程式 |
| Gateway / Ingress | 將外部網域流量轉送至 Kubernetes Service |
| NAS | 儲存圖片、檔案及備份 |

---

## 4. 已知專案與預期部署方式

以下是目前已知的專案。部署設定必須依各專案的實際架構維護。

### Chinese Artwork

```text
前端 Repository：https://github.com/AnthonyFuFu/chinese-artwork（master）
前端技術：Angular 21（已部署至 GitHub Pages）
後端 Repository：https://github.com/AnthonyFuFu/ChineseArtwork（master）
後端技術：.NET 10 / ASP.NET Core MVC、SQL Server
```

預期部署：

- `chinese-artwork` 是前後端分離的前端，預設部署至 GitHub Pages。
- `ChineseArtwork` 是 .NET 後端，提供 API，並包含管理資料的後台頁面。
- .NET 後端部署至 Kubernetes。
- Angular 前端從瀏覽器呼叫 .NET API。
- API 必須有可從外部存取的 HTTPS 網址，並依實際前端網址設定 CORS。
- 前端 Repository 的部署流程與後端的 Harbor / Argo CD 流程分開管理。

### Holiday Dessert

```text
前端 Repository：https://github.com/AnthonyFuFu/holiday-dessert（master）
前端技術：Vue 3
後端 Repository：https://github.com/AnthonyFuFu/HolidayDessert（master）
後端技術：Java 17 / Spring Boot 4、MySQL、Redis（Kafka 選用）
```

預期部署：

- `holiday-dessert` 是前後端分離的前端，預設部署至 GitHub Pages。
- `HolidayDessert` 是 Java / Spring Boot 後端，提供 API，並包含管理資料的後台頁面。
- Spring Boot 後端部署至 Kubernetes。
- Vue 前端從瀏覽器呼叫 Spring Boot API。
- API 必須有可從外部存取的 HTTPS 網址，並依實際前端網址設定 CORS。
- 前端 Repository 的部署流程與後端的 Harbor / Argo CD 流程分開管理。

### Stock Observation

```text
Repository：https://github.com/AnthonyFuFu/StockObservation（master）
技術：Java 21 / Spring Boot 4 WebFlux、R2DBC PostgreSQL
架構：前後端不分離（所有路徑在 /api 底下）
```

預期部署：

- 預設將整個 WebFlux 應用程式部署至 Kubernetes。
- 由同一個應用程式提供網站及相關後端功能。
- 除非使用者確認已拆分前後端，否則不要將其拆成獨立的前端和 API Deployment。

### TransitVerse

```text
Repository：https://github.com/AnthonyFuFu/TransitVerse（master）
技術：Next.js 16
```

預期部署：

- 已確認使用伺服器端 Route Handler（`/api/transit` 以 TDX 金鑰取得即時資料），需要部署至 Kubernetes 才有即時資料；目前使用者決定不部署，設定檔保留。
- TDX 金鑰只能放在 Kubernetes Secret，不得放入前端或 `NEXT_PUBLIC_*` 環境變數。
- 除非移除伺服器端功能，否則不要改部署到 GitHub Pages。
- 不要只根據「前端」或「Next.js」名稱推斷它一定是靜態網站。
- 修改部署方式前，先確認專案是否使用需要 Next.js Server 執行的功能。

### FabPulse

```text
前端 Repository：https://github.com/AnthonyFuFu/fab-pulse（master）
前端技術：React 19 / TypeScript / Vite
後端 Repository：https://github.com/AnthonyFuFu/FabPulse（master）
後端技術：Java 21 / Spring Boot 4、PostgreSQL、MQTT（Mosquitto）
設備模擬器 Repository：https://github.com/AnthonyFuFu/FabPulseSimulator（master）
設備模擬器技術：Java 21 / Spring Boot 4
```

- 目前只有本機開發用的 `applications/fabpulse/local/`（Docker Compose），不由 Argo CD 部署。
- Kubernetes 設定在 FabPulse 規格書的 Milestone 6 加入；前端、後端與模擬器都使用容器。
- 後端使用固定的 MQTT client ID，同一時間只能執行一個 Pod，更新策略必須是 `Recreate`。

---

## 5. GitHub Pages 與後端 API 的整合原則

當 Angular 或 Vue 前端部署在 GitHub Pages、API 部署在家中伺服器時：

1. 前端會在使用者的瀏覽器中直接呼叫 API。
2. API 必須能從網際網路連線，不能只在家中 LAN 內可用。
3. API 必須使用 HTTPS。
4. API 必須依實際前端 Origin 設定 CORS。
5. CORS 不是使用者驗證機制，不可將 CORS 當作 API 的存取控制。
6. 前端程式碼及瀏覽器可下載的設定檔都視為公開，不能放入 API Secret、資料庫密碼或 Harbor 憑證。
7. API 應自行實作所需的身分驗證、授權及輸入驗證。
8. 若家中使用 CGNAT 或無法建立外部連線，先解決外部連線問題，再設定 GitHub Pages 前端呼叫 API。
9. 不要假設 GitHub Pages 會執行後端程式；它只負責發布適合靜態託管的網站檔案。
10. 不要將私有 API、管理功能或敏感資料暴露在沒有授權保護的公開介面。

前端應透過環境設定取得 API Base URL。正式網址必須由使用者確認，不要在範例中填入未確認的真實網域。

---

## 6. 網域與流量路由

一個購買的網域可以使用多個子網域，將不同服務導向不同位置。

範例：

```text
www.example.com       → GitHub Pages 前端
api.example.com       → 家中伺服器的 Gateway / Ingress
admin.example.com     → 若有需要，可路由至受保護的管理頁面
```

`example.com` 只是佔位範例，不能直接當成正式設定。

API 有多個專案時，可以採用不同子網域，例如：

```text
chinese-artwork.example.com       → ChineseArtwork .NET API
holiday-dessert.example.com       → HolidayDessert Spring Boot API
stock.example.com                 → stock-observation
transit.example.com               → TransitVerse
```

亦可使用單一 API 子網域下的路徑區分服務，但必須確認各應用程式的路由、路徑前綴及反向代理設定相容。預設優先採用子網域，避免不必要的路徑改寫複雜度。

流量預期：

```text
使用者瀏覽器
  ├─ 靜態前端請求 → GitHub Pages
  └─ API 請求 → DNS → 家中伺服器 80/443 → Gateway / Ingress
                                              ↓
                                     Kubernetes Service
                                              ↓
                                      應用程式 Pod
```

規則：

- 外部通常只需要將 TCP 80 和 443 導向 Gateway / Ingress 入口。
- 不要為每個應用程式開不同的外部連接埠。
- Kubernetes Service 負責叢集內部的服務連線。
- 不要將 Pod IP 當成固定服務位址。
- 不要直接公開資料庫、NAS、Kubernetes API、Harbor 或 Argo CD 管理介面。
- 設定正式路由前，先確認實際使用並安裝的 Gateway API 或 Ingress Controller。
- 不要假設 K3s 預設元件已符合所有路由需求；修改前先檢查實際安裝狀態。
- 正式服務應規劃 HTTPS 憑證管理；不得假設 DNS、憑證或路由器設定已完成。
- 必須確認家中網路是否有可由外部連線的公網 IP。若使用 CGNAT，單純設定路由器連接埠轉發可能無效。

---

## 7. Repository 分工與目錄結構

各應用程式的原始碼仍放在各自的 GitHub Repository。

本 Repository 依照「應用程式／產品」分類，不依照程式語言分類。

建議結構：

```text
ApplicationDelivery/
├── AGENTS.md
├── README.md
├── config/                # settings.env（非機密設定）、applied.env（目前寫入的值）
├── secrets/               # *.env.example 範本；真實 *.env 不進 Git
├── scripts/               # configure / install-server / create-secrets / release / validate
├── infrastructure/k3s/    # K3s 與 Traefik 設定（安裝時放到主機上，不經過 Argo CD）
├── docs/                  # bootstrap.md、nas.md、database.md
├── bootstrap/
│   └── root-application.yaml
├── clusters/
│   └── production/
├── platform/
│   ├── cert-manager/
│   ├── storage/           # NAS 的 NFS PersistentVolume
│   ├── harbor/
│   ├── gateway/
│   └── monitoring/
└── applications/
    ├── chinese-artwork/
    │   ├── backend/
    │   │   ├── base/
    │   │   └── production/
    │   └── database/      # SQL Server
    ├── holiday-dessert/
    │   ├── backend/
    │   │   ├── base/
    │   │   └── production/
    │   └── database/      # MySQL、Redis
    ├── stock-observation/
    │   ├── application/
    │   │   ├── base/
    │   │   └── production/
    │   └── database/      # PostgreSQL
    ├── transit-verse/
    │   └── application/
    │       ├── base/
    │       └── production/
    └── fabpulse/
        └── local/         # 本機 Docker Compose，不由 Argo CD 部署
```

各資料夾用途：

- `applications/`：存放各個應用程式的 Kubernetes 部署設定。
- `applications/<project>/backend/`：存放獨立部署的後端設定。
- `applications/<project>/application/`：存放同一個完整應用程式的部署設定。
- `base/`：存放與環境無關或可共用的基礎設定。
- `production/`：存放正式環境的差異設定。
- `platform/`：存放整個叢集共用的平台服務設定。
- `clusters/production/`：存放正式叢集的入口、組裝或叢集層設定。
- `bootstrap/`：存放首次建立 Argo CD 管理關係所需的設定。

如果前端部署在 GitHub Pages，且不由 Kubernetes 管理，不必在 `applications/` 中為該前端建立 Kubernetes Deployment。前端 Pages 的建置及部署工作流程應留在前端自己的 Repository。

若專案架構之後改變，可依實際部署單位新增資料夾；不要為了讓所有專案看起來一致而建立不存在的元件。

---

## 8. CI/CD 流程

### GitHub Pages 前端

適用於已確認可靜態部署的 Angular、Vue 或其他前端：

```text
前端程式碼推送至 GitHub
        ↓
GitHub Actions 安裝相依套件並執行測試
        ↓
建置靜態網站
        ↓
部署至 GitHub Pages
```

此流程不需要將前端 Image 推送至 Harbor，也不需要透過 Argo CD 部署到 Kubernetes。

### Kubernetes 後端及伺服器應用程式

```text
應用程式程式碼推送至 GitHub
        ↓
GitHub Actions 執行測試
        ↓
建置 Docker Image
        ↓
視需要執行 Image 安全掃描
        ↓
推送 Image 至 Harbor
        ↓
更新 ApplicationDelivery 中的 Image 版本
        ↓
以 Pull Request 審查部署設定變更
        ↓
Argo CD 偵測 Git 變更
        ↓
Argo CD 同步 Kubernetes 設定
        ↓
Kubernetes 從 Harbor 拉取 Image 並更新應用程式
```

責任分工：

- GitHub Actions 負責 CI、測試、建置及發布。
- GitHub Pages 負責託管適合靜態部署的網站。
- Harbor 負責保存需要在伺服器執行的 Docker Images。
- Argo CD 負責根據 Git 中的部署設定同步 Kubernetes。
- 除非有明確設計與授權，GitHub Actions 不應直接操作 Kubernetes 叢集。
- 部署版本應由 Git 管理，避免只在叢集內手動修改而未更新 Git。

### Image Tag 原則

- 正式環境不要只使用可變動的 `latest` 標籤。
- 使用各應用程式 Repository CI 建立的版本 tag（master → `1.0.N`、pre-production → `qas.1.0.N`、production → `prd.1.0.N`），Image tag 與 Git tag 一致；不使用 commit SHA 作為 Image tag。
- Deployment 中應明確指定 Image Repository 和版本。
- 不要在 Git 中提交 Harbor 密碼或存取 Token。

範例：

```text
harbor.example.com/<project>/<application>:1.0.5
```

---

## 9. GitHub Actions 與 Harbor 安全原則

如果 Harbor 位於私人網路，GitHub-hosted runner 可能無法連線。

若使用 self-hosted runner：

- 僅將 Runner 配置給信任的 Repository 和工作流程。
- 不要讓不受信任的外部 Pull Request 工作流程取得 Harbor 或主機機密資料。
- Runner 只應取得完成任務所需的最小權限。
- 建議使用 Harbor Robot Account，並限制其 Repository 範圍及權限。
- 不要將 Kubernetes 管理用 kubeconfig 放在一般 CI Runner 上。
- Runner 不應獲得不必要的主機管理員權限。
- 採用 self-hosted runner 前，先說明 Runner 的網路位置、權限及風險。

---

## 10. Argo CD 與 GitOps 原則

- Argo CD 追蹤 Git 中的宣告式部署設定。
- Kubernetes 資源應透過 Git 管理，避免只靠手動操作叢集。
- Argo CD 權限應採最小權限原則。
- 正式環境部署變更應能從 Git commit 或 Pull Request 追蹤。
- 回復部署時，優先透過 Git revert 或回復到先前已知正常的 Image 版本。
- 不要將 Argo CD 管理介面預設公開到網際網路。
- 若需要外部管理，優先透過 VPN 或受控管理網路。
- 不要在未檢查設定前，假設 Argo CD 自動同步或 prune 行為已啟用。
- GitHub Pages 前端不屬於 Argo CD 的 Kubernetes 部署範圍；除非使用者明確改變架構，不要為 GitHub Pages 前端產生 Kubernetes Deployment。

---

## 11. Kubernetes 部署設定原則

- 優先沿用 Repository 已有的設計：應用程式使用 Kustomize（`base/` + `production/`），平台元件由 Argo CD 引用 Helm Chart 並搭配 `platform/*/values.yaml`。
- Image 位置與版本只寫在 `production/kustomization.yaml` 的 `images`，`base/deployment.yaml` 只寫 Image 名稱。
- 使用 `ReadWriteOnce` PVC 的 Deployment 必須使用 `Recreate` 更新策略；掛載 NAS（`ReadWriteMany`）的 Deployment 可以使用 RollingUpdate。
- NAS 儲存一律使用 `platform/storage/` 的靜態 NFS PersistentVolume（`claimRef` 綁定、`Retain`），應用程式的 PVC 以 `volumeName` 指定、`storageClassName: ""`。
- 資料庫以 StatefulSet 放在 `applications/<app>/database/`，資料使用 `local-path`，每日以 CronJob 備份到 NAS；帳密放在 `<app>-db` Secret，應用程式以 `secretKeyRef` 引用同一份。
- Argo CD 的同步順序以 `argocd.argoproj.io/sync-wave` 控制：AppProject `-2`、cert-manager 與 NAS PV `-1`、ClusterIssuer、Harbor 與監控 `0`、應用程式 `1`。
- 網域、信箱、NAS 位址、區網網段由 `scripts/configure.sh` 依 `config/settings.env` 寫入。新增含這些值的設定檔時，使用 `config/applied.env` 中目前的值（尚未設定時即為 `example.com`、`REPLACE_ME_NAS_IP` 等範例值），configure.sh 之後才能正確取代。
- Argo CD 的 Git 來源一律使用 `targetRevision: master`。
- 修改後執行 `./scripts/validate.sh` 確認可以建置並通過 schema 檢查。
- 不要為同一個用途同時加入多種設定工具，除非有明確需求。
- 每個應用程式應使用獨立的 Kubernetes Namespace，或在適當的共用 Namespace 規劃中明確隔離。
- 對外流量應先進入 Gateway / Ingress，再轉到 Kubernetes Service。
- 不要將 Pod IP 當成固定服務位址。
- 為 Deployment 設定合理的資源 requests 和 limits；數值須依主機資源及應用程式需求確認，不要任意編造。
- 視應用程式需求設定健康檢查及資源限制。
- 不要為每個應用程式建立外部 LoadBalancer，除非架構明確需要。
- 設定應具備可讀性，避免重複貼上大量相同內容。

---

## 12. 機密資料原則

下列資料不得以明文提交到 Git：

- 密碼
- API Token
- Harbor 憑證
- 私鑰
- TLS 私鑰
- 真實 kubeconfig
- 資料庫連線密碼
- NAS 帳號密碼
- 其他可以直接登入或控制服務的憑證

如果目前尚未建立機密管理方式：

1. 使用不含真實值的範例檔，命名為 `secret.example.yaml`，且不得列入 `kustomization.yaml`；並在 `secrets/<name>.env.example` 提供對應範本、在 `scripts/create-secrets.sh` 加入建立步驟。
2. 使用明確的 placeholder，例如 `REPLACE_ME`。
3. 在 README 說明如何安全地提供機密資料。
4. 不要假裝 placeholder 可以直接部署到正式環境。

可評估的機密管理方式包括 SOPS 搭配 age、Kubernetes Secret 搭配適當流程，或外部 Secret 管理系統。新增方案前，先檢查是否已有既定選擇。

若發現機密資料已經被提交，應提醒使用者立即輪替該憑證；僅從最新版本刪除檔案並不足以撤銷已外洩的憑證。

---

## 13. NAS、圖片與資料庫原則

### NAS

- NAS 主要用於圖片、檔案及備份。
- 已採用 NFS（NFSv4.1），以 Kubernetes 內建的 `nfs` volume 建立靜態 PV，不使用 CSI Driver；主機需安裝 `nfs-common`。
- 容器以固定非 root UID 寫入，NAS 端需依 `docs/nas.md` 設定擁有者或 squash。
- 不要公開 NAS 管理介面或檔案分享服務到公網。
- 不要假設 NAS 備份已經完成驗證。

### 資料庫

- 初期可將資料庫資料放在伺服器本機 SSD。
- 不應只因 NAS 方便，就預設將資料庫放在一般 NFS 共享目錄上。
- 需規劃資料庫備份到 NAS，並確認備份可以還原。
- 不要將資料庫檔案、使用者資料或備份加入 Git。
- 單機部署仍有資料遺失及服務中斷風險，設計持久化與備份時應說明限制。

---

## 14. 安全與網路原則

- 公開服務優先只開放必要的 TCP 80 和 443。
- 伺服器管理、SSH、Kubernetes API、Harbor 管理介面及 Argo CD 管理介面應限制來源。
- 不要為了測試方便而永久開放管理埠。
- 必須先確認是否有可從外部連線的公開 IP；若使用 CGNAT，單純設定路由器連接埠轉發可能無效。
- 對外 API 必須評估 HTTPS、身分驗證、授權、防火牆與更新維護。
- CORS 只處理瀏覽器跨來源請求，不等於 API 身分驗證或授權。
- 不要將公開服務入口直接指向資料庫或 NAS。
- 需要外部管理時，優先評估 VPN 或其他受控存取方式。

---

## 15. 單機架構限制

目前預設是一台伺服器執行 Kubernetes / K3s 及多個服務。

因此：

- 伺服器故障可能造成所有部署在該伺服器上的服務中斷。
- 家中斷電、網路故障或路由器故障都可能造成服務無法連線。
- 單機 K3s 不代表具備多節點高可用。
- 本機 SSD 故障可能影響資料庫及應用程式。
- NAS 備份不代表已具備完整災難復原能力。
- 不得將此架構描述為企業級高可用架構。
- 若日後需要高可用或更強的災難復原能力，需另外規劃多節點、異地備份、備援網路及復原演練。

---

## 16. 分階段實作建議

AI 應以小步驟協助實作，避免一次產生整套未驗證的基礎設施。

### Phase 1：確認基礎條件

確認：

- 伺服器作業系統及版本。
- CPU、記憶體與磁碟資源。
- 是否有公網 IP 或 CGNAT。
- 網域及 DNS 管理方式。
- NAS 使用 NFS 或其他存取方式。
- 哪些前端使用 GitHub Pages。
- 哪些應用程式需要部署到 Kubernetes。
- Harbor 是否已安裝。
- GitHub Actions Runner 如何連到 Harbor。
- 前端實際要呼叫的 API 網址及 CORS Origin。

### Phase 2：確認每個專案的部署型態

逐一記錄：

- GitHub Repository 名稱。
- 專案主要技術。
- 是靜態前端、前後端分離、後台加 API，還是前後端不分離。
- 是否需要 Server 執行。
- 是否需要資料庫或 NAS。
- 預計使用的網域或子網域。
- 由 GitHub Pages 還是 Kubernetes 部署。

### Phase 3：建立第一個伺服器應用程式的容器流程

完成：

- Dockerfile。
- GitHub Actions 測試與建置。
- Harbor Image 推送。
- 使用可追蹤的 Image Tag。
- 驗證 Kubernetes 能從 Harbor 拉取 Image。

### Phase 4：建立 Kubernetes 基本平台

完成：

- K3s 基本部署。
- Gateway 或 Ingress Controller 的選擇與安裝。
- Harbor Image Pull Secret。
- 第一個應用程式的 Deployment、Service 與路由。
- 基本健康檢查及資源限制。

### Phase 5：導入 GitOps

完成：

- 安裝 Argo CD。
- 建立本 Repository 的 Argo CD Application。
- 確認 Argo CD 能讀取 Git 並同步測試應用程式。
- 驗證透過 Git 變更可以完成更新及回復。

### Phase 6：部署 GitHub Pages 前端與 API 整合

完成：

- 確認前端可建置成適合 GitHub Pages 的靜態網站。
- 以 GitHub Actions 部署前端。
- 設定正式前端 API Base URL。
- 確認後端有可由外部存取的 HTTPS 網址。
- 依實際前端 Origin 設定 CORS。
- 驗證瀏覽器可正常呼叫 API。
- 確認前端沒有包含機密資料。

### Phase 7：加入網域與 HTTPS

完成：

- DNS 設定。
- GitHub Pages 網域設定（如需要）。
- Gateway / Ingress 子網域路由。
- HTTPS 憑證及續期流程。
- 外部連線及防火牆驗證。

### Phase 8：加入其他應用程式與資料服務

逐一加入：

- Chinese Artwork。
- Holiday Dessert。
- Stock Observation。
- TransitVerse。
- NAS 圖片或檔案存取。
- 資料庫與備份。
- 監控與告警。

每加入一個服務，都要單獨驗證部署、存取、更新與回復流程。

---

## 17. AI 回覆及產出要求

協助本 Repository 時，AI 應：

- 使用繁體中文說明設計與操作。
- 保留程式碼、Kubernetes 欄位、工具名稱及檔案名稱原文。
- 新增檔案時列出檔案路徑。
- 說明每個檔案的用途及與 Argo CD 的關係。
- 提供部署前的檢查方式。
- 提供必要時的驗證命令，但不要假裝命令已在使用者環境執行。
- 標示需要使用者替換的網域、Namespace、Image 名稱和機密資料。
- 清楚指出哪些值是範例、哪些值必須由使用者確認。
- 對破壞性或可能中斷服務的操作先警告。
- 不要將尚未驗證的範例描述為可直接用於正式環境。
