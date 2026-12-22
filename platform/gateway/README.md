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

## 尚未設定

| 項目 | 說明 |
|------|------|
| HTTP 自動導向 HTTPS | 可透過 K3s 的 `HelmChartConfig`（`kube-system/traefik`）設定 `ports.web.redirections`；需先確認不影響 HTTP-01 驗證後再加入 |
| RTMP / WebRTC 對外 | stock-observation 直播推流需要額外的 TCP / UDP entrypoint，尚未規劃 |
| 管理介面 | Argo CD、Harbor、Grafana 不透過 Traefik 對外公開；需要外部管理時優先使用 VPN |
