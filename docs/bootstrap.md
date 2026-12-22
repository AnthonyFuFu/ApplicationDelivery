# 首次部署步驟

本文件說明在**伺服器上**第一次啟用 GitOps 的順序。所有指令都要在能操作該叢集的機器上執行；本 Repository 只保存設定，不會自動執行任何指令。

> 標示 `REPLACE_ME` 的值必須由使用者確認後填入。

---

## 0. 前置條件

| 項目 | 確認方式 |
|------|---------|
| K3s 已安裝且內建 Traefik 正常 | `kubectl -n kube-system get pods -l app.kubernetes.io/name=traefik` |
| 預設 StorageClass 為 `local-path` | `kubectl get storageclass` |
| Harbor 已安裝，且建立 `chinese-artwork`、`holiday-dessert`、`stock-observation`、`transit-verse` 四個 project | Harbor 管理介面 |
| 網域 DNS 已指向家中公網 IP，路由器已轉送 TCP 80 / 443 | `dig <子網域>`、從外部網路連線測試 |
| Argo CD 已安裝於 `argocd` Namespace | `kubectl -n argocd get pods` |

---

## 1. 填入正式值

在本 Repository 修改下列 placeholder，並透過 Pull Request 合併到 `master`：

| 檔案 | 要改的值 |
|------|---------|
| `platform/cert-manager/cluster-issuer.yaml` | `REPLACE_WITH_YOUR_EMAIL` |
| `applications/*/production/ingress.yaml` | `*.example.com` 子網域（`host` 與 `tls.hosts` 兩處） |
| `applications/*/production/kustomization.yaml` | `harbor.example.com` |
| `applications/*/production/configmap.yaml` | `REPLACE_ME_DB_HOST` 等相依服務位址 |
| `applications/holiday-dessert/backend/production/configmap.yaml` | `WEB_PATH` |

---

## 2. 建立機密資料（不放在 Git）

Secret 必須在 Argo CD 同步應用程式**之前**建立，否則 Pod 會停在 `CreateContainerConfigError`。

### 2-1. 建立 Namespace

```bash
for ns in chinese-artwork holiday-dessert stock-observation transit-verse monitoring; do
  kubectl create namespace "$ns" --dry-run=client -o yaml | kubectl apply -f -
done
```

### 2-2. Harbor 拉取 Image 用的 Secret

每個應用程式 Namespace 都需要 `harbor-registry`。建議使用 Harbor **Robot Account**，並只給 pull 權限：

```bash
for ns in chinese-artwork holiday-dessert stock-observation transit-verse; do
  kubectl -n "$ns" create secret docker-registry harbor-registry \
    --docker-server='REPLACE_ME_HARBOR_HOST' \
    --docker-username='REPLACE_ME_ROBOT_ACCOUNT' \
    --docker-password='REPLACE_ME_ROBOT_TOKEN'
done
```

### 2-3. 各應用程式的 Secret

依各目錄的 `secret.example.yaml` 開頭說明建立：

| Namespace | Secret | 範例檔 |
|-----------|--------|-------|
| `chinese-artwork` | `chinese-artwork-secrets` | `applications/chinese-artwork/backend/production/secret.example.yaml` |
| `holiday-dessert` | `holiday-dessert-secrets` | `applications/holiday-dessert/backend/production/secret.example.yaml` |
| `stock-observation` | `stock-observation-secrets` | `applications/stock-observation/application/production/secret.example.yaml` |
| `transit-verse` | `transit-verse-secrets` | `applications/transit-verse/application/production/secret.example.yaml` |

### 2-4. Grafana 管理員帳號

```bash
kubectl -n monitoring create secret generic grafana-admin \
  --from-literal=admin-user='admin' \
  --from-literal=admin-password='REPLACE_ME'
```

> 若日後要把 Secret 也納入 Git 管理，可評估 SOPS + age 或 Sealed Secrets；導入前先更新本文件與 `AGENTS.md`。

---

## 3. 啟用 Argo CD 管理

```bash
kubectl apply -f bootstrap/root-application.yaml
```

`production-root` 會讀取 `clusters/production/`，依序建立：

| Sync wave | 資源 |
|:---------:|------|
| -2 | AppProject：`application-delivery`、`platform` |
| -1 | `platform-cert-manager`（cert-manager 與 CRD） |
| 0 | `platform-cert-manager-issuer`（ClusterIssuer）、`platform-monitoring` |
| 1 | 四個應用程式 |

> `platform-monitoring` 沒有設定自動同步，第一次需要在 Argo CD 介面或以 `argocd app sync platform-monitoring` 手動同步。

---

## 4. 驗證

```bash
kubectl -n argocd get applications                 # 全部 Synced / Healthy
kubectl get clusterissuer                          # READY = True
kubectl -n holiday-dessert get pods,pvc,ingress    # 其他 Namespace 同理
kubectl -n holiday-dessert get certificate         # 憑證 READY = True
curl -I https://<子網域>                            # staging 憑證需加 -k
```

確認 staging 憑證能成功簽發後，把各 `ingress.yaml` 的 `cert-manager.io/cluster-issuer` 改成 `letsencrypt-production`。

---

## 5. 回復方式

| 狀況 | 做法 |
|------|------|
| 新版本有問題 | 在本 Repository `git revert` 該次更新 Image tag 的 commit，Argo CD 會同步回前一版 |
| 想暫停自動同步 | 在 Argo CD 介面關閉該 Application 的 Auto-Sync，排查完再開啟 |
| 誤刪 Application | `prune` 與 finalizer 皆未啟用，刪除 Application 不會刪除叢集內的資源與 PVC；重新 `kubectl apply` 根 Application 即可恢復 |

⚠️ 刪除 Namespace 或 PVC 會連同 local-path 上的資料一起刪除，執行前務必先確認備份。
