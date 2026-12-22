# MediaMTX（直播）元件

stock-observation 的直播流程是：主播推流 → MediaMTX → 應用程式代理 HLS → 觀眾瀏覽器。
這個 Kustomize Component 會把 MediaMTX 以 sidecar 加進 stock-observation 的 Pod。

## 啟用

在 `../../production/kustomization.yaml` 取消 `components` 的註解。

## 目前的限制（啟用前請先確認）

| 項目 | 狀況 |
|------|------|
| 觀看直播（HLS） | ✅ 可用：應用程式透過 `localhost:8888` 代理 HLS，走原本的 HTTPS 網域 |
| 從外部以 OBS / FFmpeg 推流（RTMP 1935） | ❌ 尚未開放：需要在 Traefik 新增 TCP entrypoint 並在路由器轉送 1935，且應先加上推流驗證 |
| 瀏覽器直播（WebRTC / WHIP 8889） | ❌ 無法使用：`broadcast.html`、`watch.html` 寫死連到 `localhost`，而且 WebRTC 需要額外開放 UDP |

要讓外部推流或瀏覽器直播可用，需要先修改 stock-observation 的前端設定，
並規劃 RTMP / WebRTC 的對外連線與驗證方式。
