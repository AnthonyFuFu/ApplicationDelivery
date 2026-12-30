# NAS 設定

應用程式的圖片、影片與資料庫備份存放在 NAS，透過 NFS 掛載到 Kubernetes。
資料庫本身放在部署電腦的本機磁碟（NFS 上執行資料庫容易損壞且效能差），每天備份到 NAS。

---

## 1. 資料夾結構

在 `NAS_EXPORT_ROOT`（`config/settings.env`）底下建立：

```text
<NAS_EXPORT_ROOT>/
├── holiday-dessert/
│   └── upload/                  HolidayDessert 後台上傳的商品圖片        → Pod 內 /data/upload
├── chinese-artwork/
│   └── data/
│       ├── upload/              ChineseArtwork 的圖片                    → Pod 內 /app/wwwroot/upload
│       └── dataprotection-keys/ 登入 Cookie 加密金鑰                     → Pod 內 ~/.aspnet/DataProtection-Keys
├── stock-observation/
│   └── videos/                  stock-observation 的影片                 → Pod 內 /data/videos
└── backups/
    ├── holiday-dessert/         MySQL 每日備份（*.sql.gz，保留 14 天）
    ├── chinese-artwork/         SQL Server 每日備份（*.bak，保留 14 天）
    ├── stock-observation/       PostgreSQL 每日備份（*.dump，保留 14 天）
    └── fabpulse/                PostgreSQL 每日備份（*.dump，保留 14 天）
```

對應的 PersistentVolume 定義在 [platform/storage/nas-persistent-volumes.yaml](../platform/storage/nas-persistent-volumes.yaml)。
若 NAS 上已經有既有的圖片或影片資料夾，可以直接把對應 PV 的 `nfs.path` 改成那個資料夾，不必搬檔案。

---

## 2. NFS 權限

各容器以固定的非 root UID 寫入檔案，NAS 必須允許這些 UID 寫入：

| 資料夾 | 寫入的 UID:GID |
|--------|---------------|
| `holiday-dessert/upload` | 1000:1000 |
| `chinese-artwork/data`（含子資料夾） | 1654:1654 |
| `stock-observation/videos` | 1000:1000 |
| `backups/holiday-dessert` | 1000:1000（備份 Job） |
| `backups/stock-observation`、`backups/fabpulse` | 1000:1000（備份 Job） |
| `backups/chinese-artwork` | 10001:10001（SQL Server 程序直接寫入） |

NFS 掛載時 Kubernetes 的 `fsGroup` 不會自動修改擁有者，因此擇一處理：

**做法 A：在 NAS 上設定擁有者（建議）**

以 SSH 登入 NAS（或在已掛載的 Linux 上）執行：

```bash
cd <NAS_EXPORT_ROOT>
mkdir -p holiday-dessert/upload chinese-artwork/data/upload chinese-artwork/data/dataprotection-keys \
         stock-observation/videos backups/holiday-dessert backups/chinese-artwork backups/stock-observation backups/fabpulse
chown -R 1000:1000   holiday-dessert stock-observation backups/holiday-dessert backups/stock-observation backups/fabpulse
chown -R 1654:1654   chinese-artwork
chown -R 10001:10001 backups/chinese-artwork
chmod -R u+rwX,g+rwX holiday-dessert chinese-artwork stock-observation backups
```

NFS 規則的 Squash 維持「No mapping」（Synology 用語；即不做 all_squash）即可，不需要 no_root_squash。

**做法 B：把所有使用者對應到同一帳號**

在 NAS 的 NFS 規則設定 `all_squash`（Synology：「將所有使用者對應為 admin」或指定帳號），所有寫入都會變成同一個 NAS 帳號。設定簡單，但 NAS 上無法區分是哪個服務寫入的檔案。

---

## 3. NFS 共享規則

| 項目 | 設定 |
|------|------|
| 允許的用戶端 | 只填部署電腦的 IP（`SERVER_LAN_IP`），不要用 `*` |
| 權限 | 讀寫 |
| NFS 版本 | 啟用 NFSv4.1（PV 以 `nfsvers=4.1` 掛載） |
| 安全性 | sys |
| 非同步 | 依 NAS 預設 |

以 Synology 為例：控制台 → 檔案服務 → 啟用 NFS（最高版本 NFSv4.1）→ 共用資料夾 → 編輯 → NFS 權限 → 新增上述規則。
`NAS_EXPORT_ROOT` 填 NAS 顯示的「掛載路徑」，例如 `/volume1/k8s`（此為範例）。

不要把 NAS 的管理介面或 NFS / SMB 服務轉送到網際網路。

---

## 4. 驗證

在部署電腦上：

```bash
sudo mount -t nfs -o nfsvers=4.1 <NAS_SERVER>:<NAS_EXPORT_ROOT> /mnt && ls -la /mnt && sudo umount /mnt
```

部署後：

```bash
kubectl get pv                                   # *-nas 皆為 Bound
kubectl -n holiday-dessert exec deploy/holiday-dessert-backend -- sh -c 'touch /data/upload/.write-test && rm /data/upload/.write-test && echo OK'
kubectl -n stock-observation create job --from=cronjob/postgres-backup backup-test   # 手動跑一次備份
kubectl -n stock-observation logs job/backup-test
```

`Permission denied` 表示 NAS 上的擁有者或 squash 設定不符合第 2 節。

---

## 5. 限制

- NAS 或網路中斷時，掛載 NAS 的 Pod 讀寫會卡住（`hard` 掛載，恢復後自動繼續），應用程式可能暫時無回應。
- PV 的 `capacity` 只是標示，NFS 不會限制實際用量，請在 NAS 上設定配額或監控空間。
- NAS 備份不等於異地備份；重要資料建議再以 NAS 的 Hyper Backup 等功能複製到另一處。
