#!/usr/bin/env bash
# 在部署電腦上手動發布一個應用程式：
#   取得版本 tag 的原始碼 → docker build → 推送到 Harbor → 更新 production kustomization 的 newTag
#
# 用法：
#   ./scripts/release.sh <app> [version] [--commit]
#     app：chinese-artwork | holiday-dessert | stock-observation | transit-verse
#          | fabpulse-backend | fabpulse-frontend | fabpulse-simulator
#     version：應用程式 Repository 的版本 Git tag（由該 Repository 的 CI 建立，例如 1.0.5、prd.1.0.2），
#              預設為最新的 1.0.N；Image tag 與 newTag 都使用這個版本，不接受分支或 commit SHA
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
version=""
commit=false
for arg in "${@:2}"; do
  case "$arg" in
    --commit) commit=true ;;
    *) version="$arg" ;;
  esac
done

case "$app" in
  chinese-artwork)
    repo=https://github.com/AnthonyFuFu/ChineseArtwork.git
    image=chinese-artwork/chinese-artwork-backend
    overlay=applications/chinese-artwork/backend/production ;;
  holiday-dessert)
    repo=https://github.com/AnthonyFuFu/HolidayDessert.git
    image=holiday-dessert/holiday-dessert-backend
    overlay=applications/holiday-dessert/backend/production ;;
  stock-observation)
    repo=https://github.com/AnthonyFuFu/StockObservation.git
    image=stock-observation/stock-observation
    overlay=applications/stock-observation/application/production ;;
  transit-verse)
    repo=https://github.com/AnthonyFuFu/TransitVerse.git
    image=transit-verse/transit-verse
    overlay=applications/transit-verse/application/production ;;
  fabpulse-backend)
    repo=https://github.com/AnthonyFuFu/FabPulse.git
    image=fabpulse/fabpulse-backend
    overlay=applications/fabpulse/backend ;;
  fabpulse-frontend)
    repo=https://github.com/AnthonyFuFu/fab-pulse.git
    image=fabpulse/fabpulse-frontend
    overlay=applications/fabpulse/frontend ;;
  fabpulse-simulator)
    repo=https://github.com/AnthonyFuFu/FabPulseSimulator.git
    image=fabpulse/fabpulse-simulator
    overlay=applications/fabpulse/simulator ;;
  *)
    sed -n '2,14p' "$0"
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

echo "==> 取得 ${repo}"
git clone --quiet "$repo" "$work/src"

# 未指定版本時，使用 master 的最新版本 tag（1.0.N；不含 qas. / prd. 前綴）
if [[ -z "$version" ]]; then
  version="$(git -C "$work/src" tag --list '1.0.*' --sort=-version:refname | head -n 1)"
  if [[ -z "$version" ]]; then
    echo "✗ ${repo} 尚無版本 tag，請先讓該 Repository 的 CI 在 master 跑完" >&2
    exit 1
  fi
fi

# 只部署 CI 建立的版本 tag，確保 Harbor Image 與 newTag 都是可追蹤的版本號
if ! [[ "$version" =~ ^((qas|prd)\.)?[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "✗ 版本格式不正確：${version}（應為 1.0.N、qas.1.0.N 或 prd.1.0.N）" >&2
  exit 1
fi
if ! git -C "$work/src" rev-parse --quiet --verify "refs/tags/${version}" >/dev/null; then
  echo "✗ ${repo} 沒有版本 tag：${version}" >&2
  exit 1
fi

git -C "$work/src" checkout --quiet "refs/tags/${version}"
target="${registry}/${image}:${version}"

# 同一個版本只建置一次：Harbor 已有這個 tag 時直接沿用，不覆蓋既有 Image
if docker manifest inspect "$target" >/dev/null 2>&1; then
  echo "==> Harbor 已有 ${target}，略過建置與推送"
else
  echo "==> 建置 ${target}"
  docker build --pull -t "$target" "$work/src"

  echo "==> 推送到 Harbor"
  docker push "$target"
fi

echo "==> 更新 ${overlay}/kustomization.yaml 的 newTag → ${version}"
# 每個應用程式的 kustomization 只有一個 images 項目
TAG="$version" perl -pi -e 's/^(\s*newTag:\s*).*/$1"$ENV{TAG}"/' "${overlay}/kustomization.yaml"
git --no-pager diff -- "${overlay}/kustomization.yaml"

if $commit; then
  git add "${overlay}/kustomization.yaml"
  git commit -m "release(${app}): ${version}"
  git push
  echo "已 push，Argo CD 會在下次輪詢（預設約 3 分鐘）時同步。"
else
  echo "確認無誤後 commit 並 push，Argo CD 才會部署新版本。"
fi
