# 首次部署步驟

本文件說明從一台空的部署電腦開始，到所有應用程式可以透過網域連線的完整順序。
本 Repository 只保存設定與腳本，不會自動執行任何指令；以下指令都要由你在對應的機器上執行。

> 標示 `REPLACE_ME` 的值必須由你確認後填入。這是**單機部署**，伺服器、網路或電源故障時所有服務都會中斷。

```text
網際網路 ──▶ 路由器 TCP 80/443 ──▶ 部署電腦（K3s）
                                     │
                                     └─ Traefik（統一入口，依子網域轉送）
                                          ├─ chinese-artwork.<DOMAIN>     → chinese-artwork :8080 ─┐
                                          ├─ holiday-dessert.<DOMAIN>     → holiday-dessert :8080 ─┤
                                          ├─ stock.<DOMAIN>               → stock-observation :8080 ┤─ NAS（NFS）
                                          ├─ transit.<DOMAIN>             → transit-verse :3000     │   圖片、影片、備份
                                          └─ harbor.<DOMAIN>（只限區網）   → Harbor                  ┘
```

---

## 0. 前置條件

部署電腦尚未安裝 Ubuntu 時，先照 [server-install.md](server-install.md) 重灌。

| 項目 | 說明 |
|------|------|
| 部署電腦 | Ubuntu 24.04 LTS、**x86-64**（SQL Server 不支援 ARM）。記憶體建議 16 GB 以上（應用程式與資料庫 limits 合計約 6.3 GB、監控約 1.3 GB，另需 Harbor 約 2 GB、Argo CD 與 K3s 約 1.5 GB，此為估計值）。系統碟建議 256 GB 以上，安裝 Ubuntu 時要把 `ubuntu-lv` 擴大到整顆磁碟 |
| 固定區網 IP | 在路由器為部署電腦保留固定 IP，填入 `SERVER_LAN_IP` |
| 網域 DNS | `chinese-artwork`、`holiday-dessert`、`stock`、`transit`、`fabpulse`、`harbor` 六個子網域的 A 記錄指向家中公網 IP（或以 `*.<DOMAIN>` 萬用記錄） |
| 路由器 | TCP 80、443 轉送到部署電腦。**不要**轉送 6443（Kubernetes API）或 SSH |
| 公網 IP | 若電信業者使用 CGNAT，連接埠轉送無效，需先向業者申請公網 IP 或改用 Tunnel |
| NAS | 已開啟 NFS，並依 [nas.md](nas.md) 建立資料夾、設定權限 |

> Harbor 雖然只允許區網連線，Let's Encrypt 仍需要從網際網路以 HTTP（80）驗證 `harbor.<DOMAIN>`，因此 DNS 與 80 埠轉送也要涵蓋 harbor 子網域。

---

## 1. 填寫設定並推送（在你平常開發的電腦）

```bash
cd ApplicationDelivery
vi config/settings.env           # DOMAIN、ACME_EMAIL、NAS_SERVER、NAS_EXPORT_ROOT、SERVER_LAN_IP、LAN_CIDR
./scripts/configure.sh --dry-run # 預覽會改哪些檔案
./scripts/configure.sh           # 把設定值寫入 applications/、platform/
./scripts/validate.sh            # 需要 kustomize、kubeconform
git diff                         # 檢查
git commit -am "configure production values" && git push
```

`configure.sh` 會改寫：Ingress 子網域、Harbor 網址與 Image 位置、ClusterIssuer 信箱、NAS 位址與路徑、Harbor 允許的區網網段、CORS 前端網址。之後要改值，只要再改 `settings.env` 並重新執行。

其他需要手動確認的值：

| 檔案 | 值 |
|------|----|
| `applications/holiday-dessert/backend/production/configmap.yaml` | `OPENSEARCH_IP`（未使用搜尋功能可先保留） |
| `platform/storage/nas-persistent-volumes.yaml` | 若 NAS 上已有既有的圖片、影片資料夾，可把各 PV 的 `path` 改成該資料夾 |

---

## 2. 安裝 K3s 與 Argo CD（在部署電腦）

```bash
git clone https://github.com/AnthonyFuFu/ApplicationDelivery.git
cd ApplicationDelivery
sudo ./scripts/install-server.sh --with-docker
```

腳本會安裝 nfs-common 並測試 NAS 掛載、把各子網域寫入 `/etc/hosts` 指向 `SERVER_LAN_IP`、放入 [infrastructure/k3s/](../infrastructure/k3s/) 的設定、安裝固定版本的 K3s（v1.37.4+k3s1）與 Argo CD（v3.6.7）、安裝 Docker。完成後重新登入，讓 docker 群組生效。

---

## 3. 建立機密資料（在部署電腦，不放在 Git）

```bash
for f in secrets/*.env.example; do cp -n "$f" "${f%.example}"; done
vi secrets/*.env                 # 把 REPLACE_ME 換成真實值；registry.env 先跳過
./scripts/create-secrets.sh
```

| 檔案 | 建立的 Secret |
|------|--------------|
| `holiday-dessert-db.env` | `holiday-dessert/holiday-dessert-db`（MySQL、Redis 帳密） |
| `holiday-dessert.env` | `holiday-dessert/holiday-dessert-secrets`（JWT、OAuth、Azure、AWS…） |
| `chinese-artwork-db.env` | `chinese-artwork/chinese-artwork-db`（SQL Server sa 密碼） |
| `stock-observation-db.env` | `stock-observation/stock-observation-db`（PostgreSQL 帳密） |
| `stock-observation.env` | `stock-observation/stock-observation-secrets`（Finnhub） |
| `chinese-artwork.env` | `chinese-artwork/chinese-artwork-secrets`（前台註冊的 Google 與寄信設定，可不建立） |
| `transit-verse.env` | `transit-verse/transit-verse-secrets`（TDX，可留空） |
| `fabpulse.env` | `fabpulse/fabpulse-secrets`（PostgreSQL、MQTT 帳密） |
| `harbor.env` | `harbor/harbor-admin`、`harbor/harbor-secret-key` |
| `grafana.env` | `monitoring/grafana-admin` |
| `registry.env` | 五個應用程式 Namespace 的 `harbor-registry`（第 5 步再填） |

`secrets/*.env` 已被 `.gitignore` 排除，請另外妥善保存（例如密碼管理器）。資料庫第一次啟動後，修改 `*-db.env` 不會改到資料庫內的密碼。

Vault（`https://<SERVER_IP>:30820`，只限區網）保存一份 `secrets/*.env` 的副本。執行 `./scripts/vault-sync.sh` 可同步並解鎖；server 重開機後 Vault 會上鎖，需再執行一次。應用程式不從 Vault 讀取密碼，上鎖不影響網站。

---

## 4. 交給 Argo CD 管理

```bash
kubectl apply -f bootstrap/root-application.yaml
kubectl -n argocd get applications -w
```

`production-root` 讀取 `clusters/production/`，依序建立：

| Sync wave | Application | 內容 | 自動同步 |
|:---------:|-------------|------|:-------:|
| -2 | — | AppProject：`application-delivery`、`platform` | ✓ |
| -1 | `platform-cert-manager` | cert-manager 與 CRD | ✓ |
| -1 | `platform-storage` | NAS 的 NFS PersistentVolume | ✓ |
| 0 | `platform-cert-manager-issuer` | Let's Encrypt staging / production ClusterIssuer | ✓ |
| 0 | `platform-harbor` | Harbor | 手動 |
| 0 | `platform-monitoring` | Prometheus、Grafana | 手動 |
| 1 | 四個應用程式 | 應用程式、資料庫、備份 CronJob | ✓ |

Argo CD 管理介面不對外公開，以 port-forward 連線：

```bash
kubectl -n argocd port-forward svc/argocd-server 8080:443
# 瀏覽 https://localhost:8080，帳號 admin
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d
```

在介面中手動 Sync `platform-harbor` 與 `platform-monitoring`。

此時應用程式的 Pod 會停在 `ImagePullBackOff`，因為 Harbor 還沒有 Image。資料庫會先啟動。

---

## 5. 設定 Harbor（在區網內的瀏覽器）

1. 確認憑證：`kubectl -n harbor get certificate`（READY = True）
2. 瀏覽 `https://harbor.<DOMAIN>`，以 `admin` 與 `HARBOR_ADMIN_PASSWORD` 登入
3. 建立五個 Project（Private）：`chinese-artwork`、`holiday-dessert`、`stock-observation`、`transit-verse`、`fabpulse`
4. 建立兩個 Robot Account（系統層級，涵蓋上述五個 Project）：
   - **pull**：只有 Pull 權限 → 填入 `secrets/registry.env`，再執行 `./scripts/create-secrets.sh`
   - **push**：Push + Pull 權限 → 在部署電腦執行 `docker login harbor.<DOMAIN>`

---

## 6. 匯入資料庫資料

依 [database.md](database.md) 把既有的 SQL 匯入 MySQL、PostgreSQL、SQL Server。

---

## 7. 發布應用程式

```bash
./scripts/release.sh chinese-artwork   --commit
./scripts/release.sh holiday-dessert   --commit
./scripts/release.sh stock-observation --commit
./scripts/release.sh transit-verse     --commit
./scripts/release.sh fabpulse-backend   --commit
./scripts/release.sh fabpulse-frontend  --commit
./scripts/release.sh fabpulse-simulator --commit
```

每次會從 GitHub 取得最新版本 tag（`1.0.N`，由各應用程式 Repository 的 CI 建立）的原始碼、建置 Image、推送到 Harbor（Tag 為該版本）、更新 `production/kustomization.yaml` 並 push。Argo CD 約 3 分鐘內同步。

要發布或回到指定版本時，在 app 後加上版本 tag，例如 `./scripts/release.sh holiday-dessert 1.0.9 --commit`；Harbor 已有該版本的 Image 時不會重新建置。

日後可改由各應用程式 Repository 的 GitHub Actions 發布，見 [templates/github-actions/harbor-release.yml](../templates/github-actions/harbor-release.yml)。

---

## 8. 驗證並切換正式憑證

```bash
kubectl -n argocd get applications                     # 全部 Synced / Healthy
kubectl get pv                                         # NAS 的 PV 皆為 Bound
kubectl -n holiday-dessert get pods,pvc,ingress,certificate
curl -kI https://holiday-dessert.<DOMAIN>/
curl -kI https://chinese-artwork.<DOMAIN>/
curl -kI https://stock.<DOMAIN>/
curl -kI https://transit.<DOMAIN>/
```

應用程式的 Ingress 先使用 `letsencrypt-staging`（瀏覽器會顯示不受信任，`curl` 需加 `-k`）。確認四個憑證都能簽發後切換成正式憑證：

```bash
sed -i 's/letsencrypt-staging/letsencrypt-production/' applications/*/*/production/ingress.yaml
git commit -am "use production certificates" && git push
```

再到 GitHub Pages 前端確認能呼叫 API（CORS 已允許 `FRONTEND_ORIGINS`）。

---

## 9. 回復方式

| 狀況 | 做法 |
|------|------|
| 新版本有問題 | `git revert` 該次更新 Image tag 的 commit 並 push，Argo CD 會同步回前一版 |
| 想暫停自動同步 | 在 Argo CD 介面關閉該 Application 的 Auto-Sync，排查完再開啟 |
| 誤刪 Application | `prune` 與 finalizer 皆未啟用，刪除 Application 不會刪除叢集內的資源與 PVC；重新 `kubectl apply` 根 Application 即可恢復 |
| 資料庫資料損壞 | 依 [database.md](database.md) 從 NAS 備份還原 |

⚠️ 刪除 Namespace 或資料庫的 PVC（`data-mysql-0` 等）會連同本機磁碟上的資料庫一起刪除，執行前務必確認 NAS 上有可用的備份。NAS 上的圖片與影片 PV 使用 `Retain`，刪除 PVC 不會刪除 NAS 檔案。
