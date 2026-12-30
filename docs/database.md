# 資料庫：匯入、備份與還原

| 應用程式 | 資料庫 | Pod / Service | 資料庫名稱 | 帳密 Secret | 每日備份 |
|----------|--------|---------------|-----------|-------------|---------|
| holiday-dessert | MySQL 8.4 | `mysql-0` / `mysql:3306` | `holiday_dessert` | `holiday-dessert-db` | 03:00 → `backups/holiday-dessert/*.sql.gz` |
| holiday-dessert | Redis 7.4 | `redis-0` / `redis:6379` | — | `holiday-dessert-db` | 不備份（快取、可重建） |
| stock-observation | PostgreSQL 17 | `postgres-0` / `postgres:5432` | `stockdb` | `stock-observation-db` | 03:15 → `backups/stock-observation/*.dump` |
| fabpulse | PostgreSQL 18 | `postgres-0` / `postgres:5432` | `fabpulse` | `fabpulse-secrets` | 03:45 → `backups/fabpulse/*.dump` |
| chinese-artwork | SQL Server 2022 Express | `mssql-0` / `mssql:1433` | `chinese_artwork` | `chinese-artwork-db` | 03:30 → `backups/chinese-artwork/*.bak` |

資料庫只在叢集內部提供服務，沒有 Ingress，也不對外開放連接埠。資料存放在部署電腦本機磁碟（local-path），備份保留 14 天。

> 備份是否可用，必須實際還原過才算數。建議部署完成後立即做一次還原演練。

以下指令中的 `<…>` 需替換；密碼從 Secret 讀取，不會出現在指令歷史中。

---

## 1. 第一次匯入資料

應用程式不會自動建立資料表（HolidayDessert `ddl-auto: none`、ChineseArtwork 未執行 EF Migration、stock-observation 沒有 schema.sql），第一次部署後需要匯入既有的 SQL。
匯入期間可以先把對應的 Deployment 縮成 0：`kubectl -n <ns> scale deploy/<name> --replicas=0`，完成後改回 1。

### holiday-dessert（MySQL）

HolidayDessert Repository 內有 `holiday_dessert分大小寫.sql`（Linux 上的 MySQL 資料表名稱區分大小寫，正好符合這份檔案）。

```bash
kubectl -n holiday-dessert exec -i mysql-0 -- sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD" holiday_dessert' \
  < holiday_dessert分大小寫.sql
```

### stock-observation（PostgreSQL）

```bash
# 從開發機匯出：pg_dump -h localhost -U postgres -d stockdb -Fc -f stockdb.dump
kubectl -n stock-observation exec -i postgres-0 -- sh -c 'pg_restore -U "$POSTGRES_USER" -d stockdb --no-owner' \
  < stockdb.dump
# 純 SQL 檔則用：
kubectl -n stock-observation exec -i postgres-0 -- sh -c 'psql -U "$POSTGRES_USER" -d stockdb -v ON_ERROR_STOP=1' < stockdb.sql
```

### fabpulse（PostgreSQL）

FabPulse Repository 的 `fabpulse.sql`，可以重複執行，已經有的資料會保留。沒有執行之前，後端會因為找不到資料表而反覆重新啟動。

```bash
kubectl -n fabpulse exec -i postgres-0 -- sh -c 'psql -U "$POSTGRES_USER" -d fabpulse -v ON_ERROR_STOP=1' < fabpulse.sql
```

### chinese-artwork（SQL Server）

SQL Server 從 `.bak` 還原最簡單。在開發機的 SSMS 執行「備份資料庫」產生 `chinese_artwork.bak`，再：

```bash
kubectl -n chinese-artwork cp chinese_artwork.bak mssql-0:/var/opt/mssql/backup/import.bak
kubectl -n chinese-artwork exec mssql-0 -- bash -c '/opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P "$MSSQL_SA_PASSWORD" -C -Q "RESTORE FILELISTONLY FROM DISK = N'"'"'/var/opt/mssql/backup/import.bak'"'"'"'
```

依 `FILELISTONLY` 列出的邏輯名稱，執行（以下 `<LogicalData>`、`<LogicalLog>` 需替換）：

```bash
kubectl -n chinese-artwork exec mssql-0 -- bash -c '/opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P "$MSSQL_SA_PASSWORD" -C -Q "
RESTORE DATABASE [chinese_artwork] FROM DISK = N'"'"'/var/opt/mssql/backup/import.bak'"'"'
WITH MOVE N'"'"'<LogicalData>'"'"' TO N'"'"'/var/opt/mssql/data/chinese_artwork.mdf'"'"',
     MOVE N'"'"'<LogicalLog>'"'"'  TO N'"'"'/var/opt/mssql/data/chinese_artwork_log.ldf'"'"', REPLACE"'
```

若只有 `.sql` 指令碼：

```bash
kubectl -n chinese-artwork exec mssql-0 -- bash -c '/opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P "$MSSQL_SA_PASSWORD" -C -Q "CREATE DATABASE [chinese_artwork]"'
kubectl -n chinese-artwork exec -i mssql-0 -- bash -c '/opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P "$MSSQL_SA_PASSWORD" -C -d chinese_artwork -i /dev/stdin' < chinese_artwork.sql
```

> Express 版單一資料庫上限 10 GB。

---

## 2. 手動備份

```bash
kubectl -n holiday-dessert   create job --from=cronjob/mysql-backup    mysql-backup-manual
kubectl -n stock-observation create job --from=cronjob/postgres-backup postgres-backup-manual
kubectl -n fabpulse          create job --from=cronjob/postgres-backup postgres-backup-manual
kubectl -n chinese-artwork   create job --from=cronjob/mssql-backup    mssql-backup-manual
kubectl -n <ns> logs job/<job-name> --all-containers
```

---

## 3. 從 NAS 備份還原

⚠️ 還原會覆蓋目前的資料庫內容。先停應用程式、先手動備份一次目前狀態，再還原。

```bash
kubectl -n <ns> scale deploy/<app> --replicas=0
```

### MySQL

```bash
# 備份檔在 NAS：<NAS_EXPORT_ROOT>/backups/holiday-dessert/holiday_dessert-<時間>.sql.gz
gunzip -c holiday_dessert-<時間>.sql.gz | \
  kubectl -n holiday-dessert exec -i mysql-0 -- sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD"'
```

### PostgreSQL

```bash
kubectl -n stock-observation exec -i postgres-0 -- sh -c \
  'pg_restore -U "$POSTGRES_USER" -d stockdb --clean --if-exists --no-owner' < stockdb-<時間>.dump
```

### SQL Server

備份檔已在 mssql Pod 的 `/var/opt/mssql/backup`（即 NAS）：

```bash
kubectl -n chinese-artwork exec mssql-0 -- bash -c '/opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P "$MSSQL_SA_PASSWORD" -C -Q "
ALTER DATABASE [chinese_artwork] SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
RESTORE DATABASE [chinese_artwork] FROM DISK = N'"'"'/var/opt/mssql/backup/chinese_artwork-<時間>.bak'"'"' WITH REPLACE;
ALTER DATABASE [chinese_artwork] SET MULTI_USER;"'
```

完成後：

```bash
kubectl -n <ns> scale deploy/<app> --replicas=1
```

---

## 4. 修改資料庫密碼

Secret 只在資料庫**第一次**初始化時使用。之後要改密碼：

1. 先在資料庫內修改（MySQL `ALTER USER`、PostgreSQL `ALTER ROLE … PASSWORD`、SQL Server `ALTER LOGIN sa WITH PASSWORD`）
2. 再修改 `secrets/*-db.env` 並執行 `./scripts/create-secrets.sh`
3. 重新啟動應用程式：`kubectl -n <ns> rollout restart deploy/<app>`

---

## 5. 限制與待改善

- 單機、單一副本：資料庫 Pod 重啟期間服務中斷；本機磁碟故障時只能從前一天的備份還原（最多遺失約一天的資料）。
- ChineseArtwork 目前以 `sa` 連線。建議日後建立只授權 `chinese_artwork` 的專用登入帳號，再修改 `production/deployment-patch.yaml` 的連線字串。
- HolidayDessert 的 OpenSearch、Kafka 尚未部署（`OPENSEARCH_IP` 為 `REPLACE_ME`）。
