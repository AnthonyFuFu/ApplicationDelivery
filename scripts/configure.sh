#!/usr/bin/env bash
# 把 config/settings.env 的值套用到 Kubernetes 設定檔。
#
# 原理：config/applied.env 記錄「設定檔中目前實際寫著的值」（一開始是範例值，
# 例如 example.com）。本腳本把舊值逐一取代成 settings.env 的新值，再更新 applied.env。
# 因此可以重複執行；之後改網域或 NAS 位址，只要改 settings.env 再執行一次。
#
# 用法：
#   ./scripts/configure.sh            # 套用
#   ./scripts/configure.sh --dry-run  # 只列出會修改的檔案
#
# 執行後請用 git diff 檢查，再 commit / push，Argo CD 才會同步。
set -euo pipefail
cd "$(dirname "$0")/.."

dry_run=false
[[ "${1:-}" == "--dry-run" ]] && dry_run=true

settings=config/settings.env
applied=config/applied.env
# 只改部署設定，不改說明文件
targets=(applications platform clusters bootstrap)
keys=(DOMAIN ACME_EMAIL NAS_SERVER NAS_EXPORT_ROOT LAN_CIDR FRONTEND_ORIGINS)

# 讀取 KEY=VALUE 檔案中的值（不執行檔案內容）
get() {
  local file=$1 key=$2
  grep -E "^${key}=" "$file" | tail -n1 | cut -d= -f2-
}

# 各設定在 Kubernetes 設定檔中的「範例值」，與 applied.env 的初始值相同
# （不用 associative array，macOS 內建的 bash 3.2 也能執行）
placeholder() {
  case "$1" in
    DOMAIN) echo example.com ;;
    ACME_EMAIL) echo REPLACE_WITH_YOUR_EMAIL ;;
    NAS_SERVER) echo REPLACE_ME_NAS_IP ;;
    NAS_EXPORT_ROOT) echo /REPLACE_ME/application-delivery ;;
    LAN_CIDR) echo REPLACE_ME_LAN_CIDR ;;
    FRONTEND_ORIGINS) echo https://anthonyfufu.github.io ;;
  esac
}

changed=0
for key in "${keys[@]}"; do
  new="$(get "$settings" "$key")"
  old="$(get "$applied" "$key")"
  [[ -n "$old" ]] || old="$(placeholder "$key")"

  if [[ -z "$new" ]]; then
    echo "✗ ${key} 在 ${settings} 中是空的" >&2
    exit 1
  fi
  if [[ "$new" == "$old" ]]; then
    if [[ "$new" == "$(placeholder "$key")" && "$key" != FRONTEND_ORIGINS ]]; then
      echo "⚠ ${key} 仍是範例值：${new}"
    fi
    continue
  fi
  # 換行、引號會破壞 YAML；網域、IP、路徑都不應包含
  if [[ "$new" =~ [[:space:]\"\'] ]]; then
    echo "✗ ${key} 不可包含空白或引號：${new}" >&2
    exit 1
  fi

  # 以 perl 的 \Q...\E 做純文字取代（不把舊值當成正規表示式）
  files=$(grep -rlF -- "$old" "${targets[@]}" || true)
  if [[ -z "$files" ]]; then
    echo "⚠ ${key}：設定檔中找不到 ${old}，略過"
    continue
  fi
  echo "• ${key}: ${old} → ${new}"
  for f in $files; do
    echo "    ${f}"
    if ! $dry_run; then
      OLD="$old" NEW="$new" perl -pi -e 's/\Q$ENV{OLD}\E/$ENV{NEW}/g' "$f"
    fi
  done
  if ! $dry_run; then
    if grep -qE "^${key}=" "$applied"; then
      KEY="$key" NEW="$new" perl -pi -e 's/^\Q$ENV{KEY}\E=.*/$ENV{KEY}=$ENV{NEW}/' "$applied"
    else
      echo "${key}=${new}" >> "$applied"
    fi
  fi
  changed=1
done

if [[ $changed -eq 0 ]]; then
  echo "沒有需要套用的變更。"
elif $dry_run; then
  echo "（--dry-run：未修改任何檔案）"
else
  echo
  echo "完成。請執行 git diff 檢查，並視需要執行 ./scripts/validate.sh，再 commit / push。"
fi
