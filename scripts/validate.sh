#!/usr/bin/env bash
# 建置所有 Kustomize 目錄，並以 kubeconform 檢查 schema。
# 本機與 GitHub Actions 共用；需要先安裝 kustomize 與 kubeconform。
set -euo pipefail
cd "$(dirname "$0")/.."

# Argo CD、cert-manager、Traefik 等 CRD 的 schema 來自 datreeio/CRDs-catalog
CRD_SCHEMAS='https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json'

targets=(
  clusters/production
  platform/cert-manager
  platform/storage
  platform/harbor
  platform/monitoring
  platform/vault
  applications/chinese-artwork/backend/production
  applications/holiday-dessert/backend/production
  applications/stock-observation/application/production
  applications/transit-verse/application/production
)

status=0
for dir in "${targets[@]}"; do
  echo "==> ${dir}"
  if ! kustomize build "${dir}" \
      | kubeconform -strict -summary \
          -schema-location default \
          -schema-location "${CRD_SCHEMAS}" \
          -ignore-missing-schemas; then
    status=1
  fi
done

# K3s 啟動時自動套用的 Traefik 設定（不經過 Kustomize）
echo "==> infrastructure/k3s/traefik-config.yaml"
kubeconform -strict -summary -schema-location default -schema-location "${CRD_SCHEMAS}" \
  -ignore-missing-schemas infrastructure/k3s/traefik-config.yaml || status=1

# 選用元件（預設未啟用）也要能建置
echo "==> stock-observation + mediamtx component"
# kustomize 不接受絕對路徑的 resources，因此在應用程式目錄下建立暫時的 overlay
tmp="$(mktemp -d applications/stock-observation/application/.validate-XXXXXX)"
trap 'rm -rf "${tmp}"' EXIT
cat > "${tmp}/kustomization.yaml" <<'YAML'
resources:
  - ../production
components:
  - ../components/mediamtx
YAML
kustomize build "${tmp}" \
  | kubeconform -strict -summary -schema-location default -ignore-missing-schemas || status=1

exit "${status}"
