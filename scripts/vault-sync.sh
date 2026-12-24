#!/usr/bin/env bash
# 解鎖 Vault，並把 secrets/*.env 複製一份進去（本地檔案不變，作為備份）。
#
# 用法（在 server 上）：./scripts/vault-sync.sh
#   - 第一次執行：初始化 Vault、建立 admin 帳號
#   - 每次 server 重開機後：Vault 會上鎖，執行一次即可解鎖
#   - 修改 secrets/*.env 後：執行一次即可同步（有變更才會產生新版本）
#
# 解鎖金鑰與 admin 密碼存在 ~/server-secrets/vault/（不在 Git 內），請另外抄一份到密碼管理器。
# 本腳本不會顯示任何密碼。
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077

addr="${VAULT_ADDR:-https://192.168.0.188:30820}"
keys="${VAULT_KEYS_DIR:-$HOME/server-secrets/vault}"
mkdir -p "$keys"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

kubectl -n vault get secret vault-tls -o jsonpath='{.data.ca\.crt}' 2>/dev/null | base64 -d > "$tmp/ca.crt"
: > "$tmp/header"

# api <method> <path>：body 由 stdin 傳入，token 由檔案傳入，不出現在程序列表
api() {
  curl -sS --fail-with-body --max-time 30 --cacert "$tmp/ca.crt" -X "$1" \
    -H @"$tmp/header" --data-binary @- "$addr/v1/$2"
}
get() {
  curl -sS --max-time 30 --cacert "$tmp/ca.crt" -H @"$tmp/header" "$addr/v1/$1"
}

# 1. 初始化
if [[ "$(get sys/init | jq -r .initialized)" != true ]]; then
  if [[ -e "$keys/init.json" ]]; then
    echo "✗ Vault 尚未初始化，但 $keys/init.json 已存在；請先把舊檔移走再執行。" >&2
    exit 1
  fi
  echo '{"secret_shares":1,"secret_threshold":1}' | api PUT sys/init > "$keys/init.json"
  echo "✓ 已初始化，解鎖金鑰存在 $keys/init.json"
fi

# 2. 解鎖
if [[ "$(get sys/seal-status | jq -r .sealed)" != false ]]; then
  jq '{key: .keys_base64[0]}' "$keys/init.json" | api PUT sys/unseal > "$tmp/out"
  [[ "$(jq -r .sealed "$tmp/out")" == false ]] || { echo "✗ 解鎖失敗" >&2; exit 1; }
  echo "✓ 已解鎖"
fi
for _ in $(seq 30); do
  code="$(curl -s -o /dev/null -w '%{http_code}' --cacert "$tmp/ca.crt" "$addr/v1/sys/health" || true)"
  [[ "$code" == 200 ]] && break
  sleep 1
done
[[ "$code" == 200 ]] || { echo "✗ Vault 尚未就緒（HTTP $code）" >&2; exit 1; }

jq -r '"X-Vault-Token: " + .root_token' "$keys/init.json" > "$tmp/header"

# 3. 密鑰區（KV v2）與 admin 帳號
get sys/mounts > "$tmp/mounts"
if ! jq -e '.data["secret/"]' "$tmp/mounts" >/dev/null; then
  echo '{"type":"kv","options":{"version":"2"}}' | api POST sys/mounts/secret
  sleep 2
fi
get sys/auth > "$tmp/auth"
if ! jq -e '.data["userpass/"]' "$tmp/auth" >/dev/null; then
  echo '{"type":"userpass"}' | api POST sys/auth/userpass
fi
jq -n '{policy: "path \"*\" { capabilities = [\"create\",\"read\",\"update\",\"patch\",\"delete\",\"list\",\"sudo\"] }"}' \
  | api PUT sys/policies/acl/admin
if [[ "$(get auth/userpass/users/admin | jq -r '.data != null')" != true ]]; then
  [[ -s "$keys/admin-password" ]] || openssl rand -hex 16 > "$keys/admin-password"
  jq -Rn '{password: input, token_policies: ["admin"], token_ttl: "8h"}' < "$keys/admin-password" \
    | api POST auth/userpass/users/admin
  echo "✓ 已建立 admin 帳號，密碼存在 $keys/admin-password"
fi

# 4. 複製 secrets/*.env → secret/application-delivery/<檔名>，並讀回比對
fail=0
for f in secrets/*.env; do
  name="$(basename "$f" .env)"
  jq -Rn '[inputs | select(test("^[A-Za-z_][A-Za-z0-9_]*=")) | capture("^(?<key>[^=]+)=(?<value>.*)$")] | from_entries' \
    < "$f" > "$tmp/new"
  path="secret/data/application-delivery/$name"
  get "$path" | jq '.data.data // {}' > "$tmp/old"
  if [[ "$(jq -S . "$tmp/old")" == "$(jq -S . "$tmp/new")" ]]; then
    echo "= $name（無變更）"
    continue
  fi
  jq '{data: .}' "$tmp/new" | api POST "$path" > /dev/null
  get "$path" | jq '.data.data // {}' > "$tmp/old"
  if [[ "$(jq -S . "$tmp/old")" == "$(jq -S . "$tmp/new")" ]]; then
    echo "✓ $name（$(jq length "$tmp/new") 筆，已比對）"
  else
    echo "✗ $name 讀回內容不一致" >&2
    fail=1
  fi
done
exit "$fail"
