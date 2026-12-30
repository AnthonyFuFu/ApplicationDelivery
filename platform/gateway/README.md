# Gateway / Ingress

## 目前規劃

本平台預計使用 K3s 內建的 Traefik 處理 HTTP / HTTPS 流量。

目前不另外安裝第二套 Ingress Controller。

## 流量方向

```text
外部使用者
  ↓
DNS
  ↓
家中路由器 TCP 80 / 443
  ↓
K3s Traefik
  ↓
Kubernetes Ingress
  ↓
應用程式 Service
  ↓
應用程式 Pod

## HTTPS 憑證

- 各應用程式的 `ingress.yaml` 以 `cert-manager.io/cluster-issuer` annotation 申請憑證，憑證存放在 `tls.secretName` 指定的 Secret。
- ClusterIssuer 定義在 [`../cert-manager/cluster-issuer.yaml`](../cert-manager/cluster-issuer.yaml)，使用 HTTP-01 驗證，因此路由器必須將 **TCP 80** 轉送到 Traefik。
- 先使用 `letsencrypt-staging` 驗證流程，成功後再改為 `letsencrypt-production`，避免觸發 Let's Encrypt 的申請次數限制。

## 已調整的 Traefik 設定

[`infrastructure/k3s/traefik-config.yaml`](../../infrastructure/k3s/traefik-config.yaml) 是 K3s 的 `HelmChartConfig`，由 `scripts/install-server.sh` 放到 `/var/lib/rancher/k3s/server/manifests/`，K3s 會自動套用：

| 設定 | 原因 |
|------|------|
| `service.spec.externalTrafficPolicy: Local` | 保留用戶端來源 IP，Harbor 的 `lan-only`（ipAllowList）才能判斷是否來自區網 |
| `websecure` 讀寫逾時 600 秒 | Traefik v3 預設 `readTimeout` 60 秒，推送大型 Image 層、上傳影片會被中斷 |

這個檔案不經過 Argo CD；修改後需在部署電腦重新複製到上述目錄。

## 路由一覽

| 子網域 | 目標 | 限制 |
|--------|------|------|
| `chinese-artwork.<DOMAIN>` | `chinese-artwork/chinese-artwork-backend:80` → 8080 | 公開 |
| `holiday-dessert.<DOMAIN>` | `holiday-dessert/holiday-dessert-backend:80` → 8080 | 公開 |
| `stock.<DOMAIN>` | `stock-observation/stock-observation:80` → 8080 | 公開；`/` 導向 `/api/index.html` |
| `transit.<DOMAIN>` | `transit-verse/transit-verse:80` → 3000 | 目前不部署 |
| `fabpulse.<DOMAIN>` | `fabpulse/frontend:8080` | 公開查看；處理警報只限 `LAN_CIDR` |
| `harbor.<DOMAIN>` | Harbor | 只限 `LAN_CIDR` |

## 尚未設定

| 項目 | 說明 |
|------|------|
| HTTP 自動導向 HTTPS | 可在 `traefik-config.yaml` 加入導向設定；需先確認 K3s 內建 Traefik Chart 版本的參數名稱，並確認不影響 HTTP-01 驗證 |
| RTMP / WebRTC 對外 | stock-observation 只能在區域網路開直播（NodePort 30189），不對外開放推流 |
| 管理介面 | Argo CD、Grafana 不透過 Traefik 對外公開（以 `kubectl port-forward` 存取）；需要外部管理時優先使用 VPN |
