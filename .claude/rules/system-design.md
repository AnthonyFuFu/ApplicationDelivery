# 系統設計：架構與設定分層

- 分層：`infrastructure/` 是主機與 K3s、`platform/` 是共用服務、`applications/` 是應用程式、`clusters/` 告訴 Argo CD 要同步什麼。應用程式不能修改平台的設定。
- 共同的設定放 `base/`，環境差異放 `production/`，選用的功能放 `components/`；同一個值只寫在一個地方。
- 應用程式之間不共用資料庫、Secret 與 Namespace，要溝通就經由公開的 API。
- 應用程式盡量不保存狀態；檔案放 PVC、資料放資料庫，Pod 刪除後不能遺失資料。
- 目前是單機、每個服務一個副本。增加副本之前，先確認程式沒有把登入、次數限制、直播間存在記憶體。
- 新增平台元件前，先說明解決什麼問題、用多少記憶體、不裝會怎樣。這台主機的資源有限。

## 本專案的做法

- 應用程式用 Kustomize 的 `base/` 加 `production/`；平台元件由 Argo CD 引用 Helm Chart，搭配 `platform/*/values.yaml`。
- Image 版本只寫在 `production/kustomization.yaml`，使用 CI 的版本 tag，不用 `latest` 或 commit SHA。
- 每個應用程式有自己的 Namespace 與資料庫；資料庫放本機磁碟，圖片、影片與備份放 NAS。
- 新增 `production/` 目錄時，也要加進 `scripts/validate.sh` 的清單。
