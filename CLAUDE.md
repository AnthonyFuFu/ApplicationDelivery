# ApplicationDelivery（部署設定）

各專案的 Kubernetes 部署設定，由 Argo CD 依 `master` 自動同步到一台自有的 K3s 伺服器。這裡沒有應用程式原始碼。

這份檔案是每次都要遵守的重點。設計新的部署、網路、儲存或機密管理時，先讀 `AGENTS.md` 對應的章節；架構總覽見 `README.md`，安裝見 `docs/bootstrap.md`，資料庫匯入與還原見 `docs/database.md`。

## 必須遵守

- **push 到 `master` 就等於部署**：Argo CD 會直接套用到正式站。push、部署、修改正式資料庫，每次都要使用者同意；上一次的同意不能沿用。
- **修改正式資料庫前先備份**，並比對前後的筆數。`HolidayDessert` 的 SQL 會刪除所有資料表，`ChineseArtwork` 的 SQL 只適用空的資料庫，兩份都不能對正式站整份執行。
- 機密只放 `secrets/*.env`（不進 Git）與叢集的 Secret，不能顯示在輸出、對話或 commit 裡。Git 只放 `*.env.example` 與 `secret.example.yaml`。
- 不要直接用 `kubectl edit`、`apply`、`set image` 修改 Argo CD 管理的資源，會和 Git 不一致；改設定檔再 push。
- 會中斷服務或可能遺失資料的動作，先說明影響與回復方式。回復優先用 `git revert`。

## 指令

- 檢查設定，每次修改後必跑，CI 也會跑：`./scripts/validate.sh`，需要 `kustomize` 與 `kubeconform`
- 發布一個應用程式：`./scripts/release.sh <app> 1.0.N`，建置並推送 Image、更新 `newTag`；`<app>` 是 `chinese-artwork`、`holiday-dessert`、`stock-observation` 或 `transit-verse`
- 修改網域、NAS 或區網設定：改 `config/settings.env`，再執行 `./scripts/configure.sh`；不要手動逐檔替換
- 建立或更新 Secret：`./scripts/create-secrets.sh`；同步到 Vault，或重開機後解鎖：`./scripts/vault-sync.sh`

## 發布順序

1. 應用程式專案 push 到 `master`，等 CI 通過並建立 tag `1.0.N`。
2. 資料表有變動時，備份後先更新正式資料庫。
3. 在這裡執行 `release.sh`，確認差異後 commit（`release(<app>): 1.0.N`）並 push。
4. 等 Argo CD 顯示 Synced、Healthy，再打開正式網址確認；只看到 Pod 在執行不算完成。

## 設定慣例

- 應用程式用 Kustomize 的 `base/` 加 `production/`；平台元件由 Argo CD 引用 Helm Chart，搭配 `platform/*/values.yaml`。
- Image 版本只寫在 `production/kustomization.yaml`，使用 CI 的版本 tag，不用 `latest` 或 commit SHA。
- 每個應用程式有自己的 Namespace 與資料庫；資料庫放本機磁碟，圖片、影片與備份放 NAS。
- 新增 `production/` 目錄時，也要加進 `scripts/validate.sh` 的清單。

## 容易誤會的地方

- 兩個前端不在這裡部署：`chinese-artwork` 由自己的 GitHub Actions 發布到 GitHub Pages；`holiday-dessert`（Vue）的 Pages 目前刻意停用。
- 書畫與股票的後台只允許區網連線（`admin-lan-only.yaml`），從外面看到 403 是正常的。
- 直播用的 MediaMTX 是股票 Pod 裡的 sidecar，限制見 `applications/stock-observation/application/components/mediamtx/README.md`。
- 這是單機架構，不要描述成高可用。
