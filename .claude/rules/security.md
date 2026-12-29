---
paths:
  - "applications/**"
  - "platform/**"
  - "scripts/**"
  - "secrets/**"
  - "config/**"
---

# 安全設計

- 容器以非 root 執行，並設定 `allowPrivilegeEscalation: false`；需要例外時，在旁邊寫明原因。
- 對外只開放必要的網址，一律使用 HTTPS；資料庫不能公開到網際網路，管理介面只允許區網。
- 每個應用程式使用自己的資料庫帳號與最小權限。
- Secret 用名稱引用，不能出現在 ConfigMap、啟動參數或腳本輸出。
- Image 使用固定版本；升級時單獨 commit，才能單獨退回。

## 尚未達到

- 沒有 `NetworkPolicy`，不同 Namespace 的 Pod 可以互相連線。
- SQL Server 使用 `2022-latest`，不是固定版本。
