# MediaMTX（直播）元件

這個 Kustomize Component 會把 MediaMTX 以 sidecar 加進 stock-observation 的 Pod，已在 `../../production/kustomization.yaml` 啟用。

```text
主播瀏覽器 ─ https /api/admin/broadcast/{room}/whip ─ 應用程式 ─ MediaMTX :8889   建立連線
主播瀏覽器 ─ WebRTC 192.168.0.188:30189（UDP / TCP）─────────── MediaMTX          傳送影像與聲音
觀眾瀏覽器 ─ https /api/live/{room}/index.m3u8 ───────── 應用程式 ─ MediaMTX :8888   觀看（HLS）
直播結束 ─ 應用程式 ─ MediaMTX :9996 取回錄影 ─ 影片資料夾（NAS）             回放
```

| 項目 | 狀況 |
|------|------|
| 觀看直播 | 任何地方都可以，走原本的 HTTPS 網域；需登入並訂閱該專家 |
| 瀏覽器開直播 | 只能在區域網路：後台本來就限區網（`admin-lan-only.yaml`），影像也只開放區網的 30189 埠 |
| OBS / FFmpeg 推流（RTMP） | 關閉：RTMP 沒有驗證，要使用必須先加上推流驗證 |

## 注意

- 每場直播都會錄影到暫存空間（`/recordings`，上限 20 GiB，每小時約 1.2 GB），一天後自動刪除；主播勾選「保留回放」時才會存到 NAS。暫存空間超過上限時 Pod 會被重新建立，直播會中斷。
- 部署電腦的區網 IP 改變時，要同步修改 `sidecar-patch.yaml` 的 `MTX_WEBRTCADDITIONALHOSTS`，否則主播連不上。
- 直播間存在應用程式的記憶體，重新部署或重新啟動時，進行中的直播會中斷，需要重新開播。
- 要從外面開直播，除了放寬後台的來源限制，還要在路由器轉送 30189（UDP 與 TCP），並把網域加入 `MTX_WEBRTCADDITIONALHOSTS`；建議改用 VPN 連回區網。
