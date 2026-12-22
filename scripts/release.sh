#!/usr/bin/env bash
# 在部署電腦上手動發布一個應用程式：
#   取得原始碼 → docker build → 推送到 Harbor → 更新 production kustomization 的 newTag
#
# 用法：
#   ./scripts/release.sh <app> [git-ref] [--commit]
#     app：chinese-artwork | holiday-dessert | stock-observation | transit-verse
#     git-ref：分支、Tag 或 commit，預設 master
#     --commit：自動 git commit 並 push 本 Repository（Argo CD 隨後同步）
#
# 前置條件：
#   - 已安裝 Docker（sudo ./scripts/install-server.sh --with-docker）
#   - Harbor 已建立同名 Project（chinese-artwork、holiday-dessert…）
#   - 已登入：docker login harbor.<DOMAIN>（建議使用有 Push 權限的 Robot Account）
#
# 日後改由各應用程式 Repository 的 GitHub Actions 發布時，
# 可參考 templates/github-actions/harbor-release.yml。
set -euo pipefail
cd "$(dirname "$0")/.."

app="${1:-}"
ref="master"
commit=false
for arg in "${@:2}"; do
  case "$arg" in
    --commit) commit=true ;;
    *) ref="$arg" ;;
  esac
done

case "$app" in
  chinese-artwork)
    repo=https://github.com/AnthonyFuFu/chineseArtwork.git
    image=chinese-artwork/chinese-artwork-backend
    overlay=applications/chinese-artwork/backend/production ;;
  holiday-dessert)
    repo=https://github.com/AnthonyFuFu/holidayDessert.git
    image=holiday-dessert/holiday-dessert-backend
    overlay=applications/holiday-dessert/backend/production ;;
  stock-observation)
    repo=https://github.com/AnthonyFuFu/stock-observation.git
    image=stock-observation/stock-observation
    overlay=applications/stock-observation/application/production ;;
  transit-verse)
    repo=https://github.com/AnthonyFuFu/TransitVerse.git
    image=transit-verse/transit-verse
    overlay=applications/transit-verse/application/production ;;
  *)
    sed -n '2,12p' "$0"
    exit 1 ;;
esac

domain="$(grep -E '^DOMAIN=' config/settings.env | cut -d= -f2-)"
if [[ -z "$domain" || "$domain" == example.com ]]; then
  echo "✗ config/settings.env 的 DOMAIN 尚未設定" >&2
  exit 1
fi
registry="harbor.${domain}"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

echo "==> 取得 ${repo} @ ${ref}"
git clone --quiet "$repo" "$work/src"
git -C "$work/src" checkout --quiet "$ref"
sha="$(git -C "$work/src" rev-parse --short=12 HEAD)"
target="${registry}/${image}:${sha}"

echo "==> 建置 ${target}"
docker build --pull -t "$target" "$work/src"

echo "==> 推送到 Harbor"
docker push "$target"

echo "==> 更新 ${overlay}/kustomization.yaml 的 newTag → ${sha}"
# 每個 production kustomization 只有一個 images 項目
SHA="$sha" perl -pi -e 's/^(\s*newTag:\s*).*/$1"$ENV{SHA}"/' "${overlay}/kustomization.yaml"
git --no-pager diff -- "${overlay}/kustomization.yaml"

if $commit; then
  git add "${overlay}/kustomization.yaml"
  git commit -m "release(${app}): ${sha}"
  git push
  echo "已 push，Argo CD 會在下次輪詢（預設約 3 分鐘）時同步。"
else
  echo "確認無誤後 commit 並 push，Argo CD 才會部署新版本。"
fi
