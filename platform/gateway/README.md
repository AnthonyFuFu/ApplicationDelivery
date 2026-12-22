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
