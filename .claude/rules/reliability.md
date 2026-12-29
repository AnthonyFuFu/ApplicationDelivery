---
paths:
  - "applications/**"
  - "platform/**"
  - "clusters/**"
  - "scripts/**"
---

# 可靠性：健康檢查、資源與回復

- 每個應用程式都要有 `startupProbe`、`readinessProbe`、`livenessProbe`。`livenessProbe` 不檢查資料庫，否則資料庫短暫斷線會讓所有 Pod 重啟。
- 每個容器都要設定 `requests` 與記憶體 `limits`，數值依監控的實際用量調整。
- 無狀態服務用 `RollingUpdate` 且 `maxUnavailable: 0`；使用單一磁碟的資料庫不能同時跑兩個。
- 資料表變更要相容新舊兩個版本：先加欄位、部署新版、確認後才移除舊欄位。這樣才能退回上一版。
- 每個資料庫都要有每日備份並放在另一個磁碟；備份要實際還原過才算有效。
- 腳本要能重複執行，中途失敗後再跑一次不會壞掉。
- 新服務要能在 Grafana 看到狀態，並知道紀錄在哪裡看。
