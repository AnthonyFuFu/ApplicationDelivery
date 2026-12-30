#!/usr/bin/env bash
# 在部署電腦上安裝 K3s 與 Argo CD（單機部署，非高可用架構）。
#
# 假設：Ubuntu 24.04 LTS（x86-64），可連網；在本 Repository 目錄下以 sudo 執行。
#
#   git clone https://github.com/AnthonyFuFu/ApplicationDelivery.git
#   cd ApplicationDelivery
#   # 先編輯 config/settings.env、執行 ./scripts/configure.sh 並 push
#   sudo ./scripts/install-server.sh [--with-docker]
#
# 會做的事（可重複執行，已完成的步驟會略過或覆寫成相同結果）：
#   1. 安裝 nfs-common（掛載 NAS）、curl、git
#   2. 測試 NAS 的 NFS 共享能否掛載
#   3. 在 /etc/hosts 加入各子網域 → SERVER_LAN_IP（伺服器本身走區域網路連到自己）
#   4. 放入 K3s 與 Traefik 設定，安裝固定版本的 K3s
#   5. 安裝固定版本的 Argo CD
#   6. （--with-docker）安裝 Docker，供 scripts/release.sh 建置 Image
#
# 不會做的事：建立 Secret（scripts/create-secrets.sh）、套用 root Application。
set -euo pipefail
cd "$(dirname "$0")/.."

K3S_VERSION="v1.37.4+k3s1"
ARGOCD_VERSION="v3.6.7"

with_docker=false
[[ "${1:-}" == "--with-docker" ]] && with_docker=true

if [[ $EUID -ne 0 ]]; then
  echo "請以 sudo 執行：sudo $0 $*" >&2
  exit 1
fi

get() { grep -E "^$1=" config/settings.env | tail -n1 | cut -d= -f2-; }
DOMAIN="$(get DOMAIN)"
SERVER_LAN_IP="$(get SERVER_LAN_IP)"
NAS_SERVER="$(get NAS_SERVER)"
NAS_EXPORT_ROOT="$(get NAS_EXPORT_ROOT)"

for v in DOMAIN SERVER_LAN_IP NAS_SERVER NAS_EXPORT_ROOT; do
  if [[ -z "${!v}" || "${!v}" == *REPLACE_ME* || "${!v}" == example.com ]]; then
    echo "✗ config/settings.env 的 ${v} 尚未設定（目前：${!v:-空白}）" >&2
    exit 1
  fi
done
if grep -rqF 'example.com' applications platform; then
  echo "⚠ 設定檔中仍有 example.com，請先執行 ./scripts/configure.sh 並 push 到 GitHub" >&2
fi

echo "==> 1. 安裝系統套件"
apt-get update -y
apt-get install -y nfs-common curl git ca-certificates

echo "==> 2. 測試 NAS 掛載（${NAS_SERVER}:${NAS_EXPORT_ROOT}）"
mnt="$(mktemp -d)"
if mount -t nfs -o nfsvers=4.1,ro,soft,timeo=50 "${NAS_SERVER}:${NAS_EXPORT_ROOT}" "$mnt"; then
  echo "    NAS 可掛載，目前內容："
  ls -la "$mnt" | sed 's/^/    /'
  for d in holiday-dessert/upload chinese-artwork/data stock-observation/videos \
           backups/holiday-dessert backups/chinese-artwork backups/stock-observation backups/fabpulse; do
    [[ -d "$mnt/$d" ]] || echo "    ⚠ 缺少資料夾 ${d}（見 docs/nas.md）"
  done
  umount "$mnt"
else
  echo "    ⚠ 無法掛載 NAS。請確認 NAS 的 NFS 權限允許 ${SERVER_LAN_IP}（見 docs/nas.md）"
fi
rmdir "$mnt"

echo "==> 3. 更新 /etc/hosts"
hosts_block="# >>> ApplicationDelivery >>>
${SERVER_LAN_IP} harbor.${DOMAIN} chinese-artwork.${DOMAIN} holiday-dessert.${DOMAIN} stock.${DOMAIN} transit.${DOMAIN} fabpulse.${DOMAIN}
# <<< ApplicationDelivery <<<"
sed -i '/# >>> ApplicationDelivery >>>/,/# <<< ApplicationDelivery <<</d' /etc/hosts
printf '%s\n' "$hosts_block" >> /etc/hosts

echo "==> 4. 安裝 K3s ${K3S_VERSION}"
install -D -m 0600 infrastructure/k3s/config.yaml /etc/rancher/k3s/config.yaml
install -D -m 0600 infrastructure/k3s/traefik-config.yaml \
  /var/lib/rancher/k3s/server/manifests/traefik-config.yaml
if command -v k3s >/dev/null && grep -qF "${K3S_VERSION}" <<<"$(k3s --version)"; then
  echo "    K3s ${K3S_VERSION} 已安裝"
else
  curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION="${K3S_VERSION}" sh -
fi
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
echo "    等待節點就緒…"
until grep -q " Ready " <<<"$(kubectl get nodes 2>/dev/null)"; do sleep 5; done
kubectl get nodes -o wide

# 讓執行 sudo 的一般使用者也能使用 kubectl（create-secrets.sh 會用到）
if [[ -n "${SUDO_USER:-}" ]]; then
  home="$(getent passwd "$SUDO_USER" | cut -d: -f6)"
  install -D -m 0600 -o "$SUDO_USER" -g "$(id -gn "$SUDO_USER")" \
    /etc/rancher/k3s/k3s.yaml "$home/.kube/config"
  echo "    已複製 kubeconfig 到 ${home}/.kube/config"
fi

echo "==> 5. 安裝 Argo CD ${ARGOCD_VERSION}"
kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -n argocd --server-side --force-conflicts \
  -f "https://raw.githubusercontent.com/argoproj/argo-cd/${ARGOCD_VERSION}/manifests/install.yaml"
kubectl -n argocd rollout status deploy/argocd-server --timeout=10m
kubectl -n argocd rollout status deploy/argocd-repo-server --timeout=10m

if $with_docker; then
  echo "==> 6. 安裝 Docker"
  apt-get install -y docker.io docker-buildx
  systemctl enable --now docker
  [[ -n "${SUDO_USER:-}" ]] && usermod -aG docker "$SUDO_USER" \
    && echo "    已將 ${SUDO_USER} 加入 docker 群組（重新登入後生效）"
fi

cat <<EOF

完成。接下來（見 docs/bootstrap.md）：
  1. cp secrets/*.env.example 成 secrets/*.env 並填入真實值
  2. ./scripts/create-secrets.sh
  3. kubectl apply -f bootstrap/root-application.yaml
  4. Argo CD 管理介面（不對外公開）：
       kubectl -n argocd port-forward svc/argocd-server 8080:443
       初始密碼：kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d
EOF
