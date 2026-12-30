#!/usr/bin/env bash
# 依 secrets/*.env 在叢集建立（或更新）所有 Secret。
#
# 準備：
#   for f in secrets/*.env.example; do cp -n "$f" "${f%.example}"; done
#   然後編輯 secrets/*.env，把 REPLACE_ME 換成真實值（這些檔案已被 .gitignore 排除）
#
# 用法（在部署電腦上，需要可操作叢集的 kubectl）：
#   ./scripts/create-secrets.sh
#
# 可重複執行：已存在的 Secret 會被更新（kubectl apply）。
# 注意：資料庫第一次啟動後，修改 *-db.env 的密碼不會改到資料庫內的帳號密碼。
set -euo pipefail
cd "$(dirname "$0")/.."

dir=secrets
missing=0

# 從 env 檔取值（不 source，避免執行檔案內容）
get() {
  grep -E "^$2=" "$dir/$1.env" | tail -n1 | cut -d= -f2-
}

require() { # require <file> : 檔案存在且沒有 REPLACE_ME
  local f="$dir/$1.env"
  if [[ ! -f "$f" ]]; then
    echo "✗ 缺少 ${f}（請由 ${f}.example 複製）" >&2
    missing=1
    return 1
  fi
  if grep -q 'REPLACE_ME' "$f"; then
    echo "✗ ${f} 仍有 REPLACE_ME" >&2
    missing=1
    return 1
  fi
}

ensure_ns() {
  kubectl create namespace "$1" --dry-run=client -o yaml | kubectl apply -f - >/dev/null
}

# 以 env 檔整份建立 generic Secret
from_env_file() { # <namespace> <secret-name> <env-file-name>
  ensure_ns "$1"
  kubectl -n "$1" create secret generic "$2" \
    --from-env-file="$dir/$3.env" \
    --dry-run=client -o yaml | kubectl apply -f -
}

# registry.env（Harbor Robot Account）要等 Harbor 架好才能建立，因此不列為必要
for f in holiday-dessert-db holiday-dessert chinese-artwork-db stock-observation-db \
         stock-observation fabpulse harbor grafana; do
  require "$f" || true
done
[[ $missing -eq 0 ]] || { echo "請先補齊上述檔案。" >&2; exit 1; }

echo "==> 應用程式"
from_env_file holiday-dessert   holiday-dessert-db        holiday-dessert-db
from_env_file holiday-dessert   holiday-dessert-secrets   holiday-dessert
from_env_file chinese-artwork   chinese-artwork-db        chinese-artwork-db
# 選用：前台註冊的 Google 與寄信設定；更新後要重新啟動後端才會生效
if [[ -f "$dir/chinese-artwork.env" ]]; then
  from_env_file chinese-artwork chinese-artwork-secrets   chinese-artwork
fi
from_env_file stock-observation stock-observation-db      stock-observation-db
from_env_file stock-observation stock-observation-secrets stock-observation
# TransitVerse 目前不部署；恢復部署後才需要建立
if grep -qE '^ *- transit-verse.yaml' clusters/production/applications/kustomization.yaml; then
  from_env_file transit-verse   transit-verse-secrets     transit-verse
fi
from_env_file fabpulse          fabpulse-secrets          fabpulse

echo "==> Harbor"
ensure_ns harbor
secret_key="$(get harbor HARBOR_SECRET_KEY)"
if [[ ${#secret_key} -ne 16 ]]; then
  echo "✗ HARBOR_SECRET_KEY 必須剛好 16 個字元（目前 ${#secret_key}）" >&2
  exit 1
fi
kubectl -n harbor create secret generic harbor-admin \
  --from-literal=HARBOR_ADMIN_PASSWORD="$(get harbor HARBOR_ADMIN_PASSWORD)" \
  --dry-run=client -o yaml | kubectl apply -f -
kubectl -n harbor create secret generic harbor-secret-key \
  --from-literal=secretKey="$secret_key" \
  --dry-run=client -o yaml | kubectl apply -f -

echo "==> 從 Harbor 拉取 Image 的憑證（harbor-registry）"
if [[ -f "$dir/registry.env" ]] && ! grep -q REPLACE_ME "$dir/registry.env"; then
  domain="$(grep -E '^DOMAIN=' config/settings.env | cut -d= -f2-)"
  for ns in chinese-artwork holiday-dessert stock-observation transit-verse fabpulse; do
    [[ "$ns" != transit-verse ]] || grep -qE '^ *- transit-verse.yaml' clusters/production/applications/kustomization.yaml || continue
    ensure_ns "$ns"
    kubectl -n "$ns" create secret docker-registry harbor-registry \
      --docker-server="harbor.${domain}" \
      --docker-username="$(get registry HARBOR_ROBOT_USERNAME)" \
      --docker-password="$(get registry HARBOR_ROBOT_TOKEN)" \
      --dry-run=client -o yaml | kubectl apply -f -
  done
else
  echo "⚠ 略過：尚未填寫 secrets/registry.env。Harbor 架好並建立 Robot Account 後，再執行一次本腳本。"
fi

echo "==> Grafana"
ensure_ns monitoring
kubectl -n monitoring create secret generic grafana-admin \
  --from-literal=admin-user="$(get grafana GRAFANA_ADMIN_USER)" \
  --from-literal=admin-password="$(get grafana GRAFANA_ADMIN_PASSWORD)" \
  --dry-run=client -o yaml | kubectl apply -f -

echo
echo "完成。Secret 只存在叢集中；secrets/*.env 請妥善保存（例如密碼管理器），不要提交到 Git。"
