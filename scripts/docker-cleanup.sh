#!/usr/bin/env bash
# 清理這台電腦上 Docker 的舊資料；由 crontab 每天執行，也可以手動執行。
#   1. 推送到 Harbor 的 Image：每個專案只留最近建立的 KEEP 個版本
#   2. 建置快取：超過 CACHE_HOURS 沒有使用的清掉
# 不會動到：容器、Volume（資料庫資料）、其他 Image，以及容器正在使用的 Image。
# Harbor 裡的版本由 Harbor 自己的保留規則清理，不在這裡處理。
#
# 用法：./scripts/docker-cleanup.sh [--dry-run]
set -euo pipefail

KEEP=5
CACHE_HOURS=72

cd "$(dirname "${BASH_SOURCE[0]}")/.."
domain="$(sed -n 's/^DOMAIN=//p' config/settings.env | tr -d "\"'")"
[[ -n "${domain}" ]] || { echo "config/settings.env 沒有設定 DOMAIN" >&2; exit 1; }

echo "==> $(date '+%F %T') 開始清理"
# docker images 由新到舊列出，每個 Repository 跳過前 KEEP 個
old="$(docker images --filter "reference=harbor.${domain}/*/*" --format '{{.Repository}}:{{.Tag}}' \
  | grep -v ':<none>$' | awk -v keep="${KEEP}" '{ name = $0; sub(/:[^:]*$/, "", name); if (++seen[name] > keep) print }' || true)"

if [[ "${1:-}" == "--dry-run" ]]; then
  echo "會移除的 Image："; echo "${old:-（無）}"
  exit 0
fi

while read -r image; do
  [[ -n "${image}" ]] || continue
  if docker image rm "${image}" >/dev/null; then echo "已移除 ${image}"; else echo "略過 ${image}"; fi
done <<< "${old}"
docker builder prune --force --filter "until=${CACHE_HOURS}h" | tail -1
echo "==> 完成"
