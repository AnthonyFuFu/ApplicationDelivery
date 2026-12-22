# 部署電腦重灌：安裝 Ubuntu Server

本文件說明如何把目前的 Windows 電腦重灌成 Ubuntu Server，作為 ApplicationDelivery 的部署電腦。
安裝完成後，接著照 [bootstrap.md](bootstrap.md) 部署 K3s、Argo CD 與各應用程式。

> ⚠️ 安裝時會**清除整顆系統碟**，原本的 Windows 與所有檔案都會消失，無法復原。開始前請先完成第 1 節。

---

## 部署電腦與網路

| 項目 | 內容 |
|------|------|
| 作業系統 | Ubuntu Server 24.04.5 LTS（amd64），腳本以 24.04 為準 |
| CPU | Intel i3-9100F（4 核 4 緒，x86-64，**沒有內建顯示**） |
| 記憶體 | 16 GB（原本 8 GB，加裝 1 條 DDR4-2400 8 GB） |
| 系統碟 | 238 GB NVMe SSD |
| 網路 | Wi-Fi（Intel AC 8260，Ubuntu 內建驅動）；有線網卡 Intel I219-V 可日後改用 |
| 區網 IP | `192.168.0.187`（在路由器以 Wi-Fi 網卡的 MAC 保留），`LAN_CIDR=192.168.0.0/24` |
| 網域 | DuckDNS 免費子網域：`DOMAIN=<名稱>.duckdns.org` |
| 對外網路 | 中華電信 HiNet 動態公網 IP（不是 CGNAT），**雙層 NAT** |
| 安裝 USB | SanDisk 3.2Gen1，已寫入 `ubuntu-24.04.5-live-server-amd64.iso`，SHA256 驗證通過 |

雙層 NAT 的網路架構：

```text
網際網路
  ↓
中華電信數據機 192.168.1.1（公網 IP 在這台）
  ↓
自己的路由器 192.168.0.1
  ↓
部署電腦 192.168.0.187
```

---

## 1. 重灌前準備（Windows 還在時）

- [ ] 所有 Repository 都已 commit / push，CI 都是綠色勾勾。
- [ ] 私人檔案已備份（OneDrive 內的檔案在雲端，不受影響）。
- [ ] 若已填寫 `secrets/*.env`，另外保存（它們不在 Git 中）。
- [ ] 記下 Wi-Fi 網卡的 MAC：PowerShell 執行 `Get-NetAdapter -Name 'Wi-Fi' | Select MacAddress`。
- [ ] 路由器（`192.168.0.1`）以該 MAC 保留 IP `192.168.0.187`。
- [ ] 申請 DuckDNS（見第 7 節），token 存在手機或密碼管理器，**不要只存在這台電腦**。
- [ ] 在手機上記下：Wi-Fi 名稱與密碼、NAS IP 與 NFS 共享路徑、DuckDNS 名稱。
- [ ] 準備手機：之後登入 Claude Code 需要用手機開啟網址。

---

## 2. 加裝記憶體

1. 關機、**拔掉電源線**，按一下電源鍵釋放殘電。
2. 雙通道通常插 **A2 + B2**（主機板上印有 `DDR4_A2` 等字樣），以主機板說明書為準；原本那條若在 A1，可能需要一起移位。
3. 開機按 **F2 或 Del** 進入 BIOS，確認記憶體顯示 **16 GB**。

---

## 3. BIOS 設定

| 設定 | 改成 | 原因 |
|------|------|------|
| CSM（或 Boot Mode） | **Disabled**（或 **UEFI**） | 目前是傳統 BIOS 模式；改成 UEFI 才會出現「UEFI: SanDisk」開機選項 |
| Restore on AC Power Loss | **Power On** | 停電、復電後自動開機，服務自動恢復 |
| Secure Boot | 維持原設定 | Ubuntu 可在 Secure Boot 下開機 |

i3-9100F 沒有內建顯示，**螢幕線要接在顯示卡上**。

---

## 4. 安裝 Ubuntu Server

插上 USB 開機，按 **F11**（沒反應試 F8、F12、Esc）叫出開機選單，選 **UEFI: SanDisk…** → **Try or Install Ubuntu Server**。

| 畫面 | 設定 |
|------|------|
| Language | **English**（終端機顯示中文會亂碼） |
| Keyboard | English (US) |
| Type of installation | **Ubuntu Server**（不要選 minimized） |
| Network | 選 `wlp…` → **Edit Wi-Fi** → 選 Wi-Fi、輸入密碼 → 確認取得 `192.168.0.187` |
| Proxy | 留空 |
| Mirror | 預設 |
| Storage | ⚠️ **Use an entire disk**，選 **238 GB 的 NVMe**（不要選 114 GB 的 USB），勾選 LVM |
| Storage configuration | ⚠️ 在 `ubuntu-lv` 按 **Edit**，Size 填**最大值**（預設只用約 100 GB，資料庫與 Harbor 會不夠） |
| Confirm destructive action | Continue（此時 Windows 被清除） |
| Profile | Server name 例如 `homeserver`；使用者名稱用**小寫英文**；記住密碼 |
| Ubuntu Pro | Skip |
| SSH | ✅ **Install OpenSSH server** |
| Featured snaps | ❌ **全部不勾**（特別是 docker，腳本會以 apt 安裝 `docker.io`） |

安裝完成後按 **Reboot now**，看到 `Please remove the installation medium` 時**拔掉 USB** 再按 Enter。

---

## 5. 第一次登入後檢查

```bash
ip -4 a | grep 192.168        # 應看到 192.168.0.187
free -h                       # Mem 約 15Gi
df -h /                       # 約 230G
ping -c 3 google.com          # 能上網
sudo timedatectl set-timezone Asia/Taipei
```

四項都正常再繼續。

### Wi-Fi 若安裝時沒設定成功

選 **Continue without network** 裝完後，建立 `/etc/netplan/50-wifi.yaml`（介面名稱以 `ip link` 為準）：

```yaml
network:
  version: 2
  wifis:
    wlp2s0:
      dhcp4: true
      access-points:
        "REPLACE_ME_WIFI_NAME":
          password: "REPLACE_ME_WIFI_PASSWORD"
```

```bash
sudo chmod 600 /etc/netplan/50-wifi.yaml && sudo netplan apply
```

若仍無法連線，暫時接網路線完成更新再處理。

---

## 6. 安裝 Claude Code 並開始部署

Ubuntu Server 沒有桌面，無法執行 VS Code；直接在終端機使用 Claude Code。
（若想用 VS Code：在另一台有桌面的電腦安裝 VS Code 與 **Remote - SSH** 擴充套件，以 `ssh <使用者>@192.168.0.187` 連入。）

```bash
sudo apt update && sudo apt full-upgrade -y
sudo apt install -y git curl
curl -fsSL https://claude.ai/install.sh | bash
exec bash
git clone https://github.com/AnthonyFuFu/ApplicationDelivery.git
cd ApplicationDelivery
claude          # 第一次會顯示網址，用手機開啟登入
```

把下面這段貼給 Claude Code：

```text
這台電腦是 ApplicationDelivery 的部署伺服器，請先讀 AGENTS.md、README.md、docs/bootstrap.md、docs/server-install.md，
然後依照 docs/bootstrap.md 帶我一步一步完成部署。每一步做完先驗證，有破壞性的操作先問我。

伺服器資訊：
- Ubuntu Server 24.04.5、i3-9100F、16 GB RAM、238 GB NVMe
- 用 Wi-Fi 連網（Intel AC 8260），IP 已在路由器保留為 192.168.0.187，LAN 是 192.168.0.0/24
- 網域使用 DuckDNS：DOMAIN=<名稱>.duckdns.org
- 我家是雙層 NAT：中華電信數據機 192.168.1.1 → 我的路由器 192.168.0.1 → 伺服器 192.168.0.187，
  公網 IP 是 HiNet 動態 IP

請依序：
1. 關閉 Wi-Fi 省電模式（開機自動生效）
2. 設定 DuckDNS 每 5 分鐘自動更新 IP（token 我自己輸入，存在 Git 以外的地方）
3. 協助我設定 GitHub 登入（之後要 push 到 ApplicationDelivery）
4. 問我 ACME_EMAIL、NAS_SERVER、NAS_EXPORT_ROOT，填入 config/settings.env，
   執行 configure.sh、validate.sh，確認後 commit / push
5. 測試 NAS 掛載，確認 docs/nas.md 的資料夾與權限
6. 執行 sudo ./scripts/install-server.sh --with-docker
7. 協助我建立 secrets/*.env 並執行 create-secrets.sh（密碼我自己輸入，不要顯示在畫面上）
8. 引導我設定兩層路由器的 80/443 轉送，並驗證外部能連到 80/443
9. kubectl apply root application，Sync Harbor 與監控
10. 引導我在 Harbor 建立 Project 與 Robot Account
11. 依 docs/database.md 匯入三個資料庫（SQL 檔在各應用程式的 GitHub Repository）
12. 用 release.sh 依序發布四個應用程式
13. 驗證所有 Ingress、憑證，最後切換成 Let's Encrypt 正式憑證
```

---

## 7. DuckDNS（免費網域）

1. 到 <https://www.duckdns.org> 以 GitHub 或 Google 帳號登入。
2. 輸入子網域名稱（例如 `myname`）→ **add domain**，`current ip` 會自動填入目前的公網 IP。
3. 保存頁面上方的 **token**（等同密碼，**不得放入 Git**）。
4. `config/settings.env` 填 `DOMAIN=myname.duckdns.org`。

DuckDNS 會把所有下一層子網域（`harbor.myname.duckdns.org`、`stock.myname.duckdns.org`…）都指向同一個 IP，不需要另外設定 DNS 記錄。
HiNet 是動態 IP，部署電腦需要定期更新 DuckDNS（第 6 節的步驟 2）。

日後改用付費網域時，修改 `settings.env` 的 `DOMAIN`、重新執行 `./scripts/configure.sh` 並 push 即可。
DuckDNS 子網域無法加入 Cloudflare，因此不能搭配 Cloudflare Tunnel；目前不是 CGNAT，不需要 Tunnel。

---

## 8. 雙層 NAT 的連接埠轉送（伺服器裝好後）

擇一：

**做法 A：兩台都設定轉送**

1. 登入自己的路由器 `http://192.168.0.1`，在狀態頁查它的 WAN IP（應為 `192.168.1.x`）。
2. 自己的路由器：連接埠轉送 TCP 80、443 → `192.168.0.187`。
3. 中華電信數據機 `http://192.168.1.1`（帳密通常在數據機背面）：DMZ 指向第 1 步的 `192.168.1.x`，或轉送 TCP 80、443 → `192.168.1.x`。

**做法 B：數據機改橋接模式**

請中華電信（0800-080-123）將數據機改為橋接，或由自己的路由器撥 PPPoE，只需設定一層轉送。

只轉送 80 與 443。**不要**轉送 22（SSH）、6443（Kubernetes API）或 NAS 的任何連接埠。

---

## 9. 常見問題

| 狀況 | 處理 |
|------|------|
| 開機選單沒有「UEFI: SanDisk」 | 確認 BIOS 的 CSM 已關閉；改插主機背後的 USB 孔 |
| 螢幕全黑 | 螢幕線接到顯示卡 |
| 重開機又回到安裝畫面 | USB 沒拔，拔掉後重開 |
| IP 不是 `192.168.0.187` | 檢查路由器的 IP 保留是否使用 Wi-Fi 網卡的 MAC |
| Windows 插入 USB 時要求格式化 | 一律按**取消**，格式化後 USB 需重新製作 |
| 根目錄只有約 100 GB | 安裝時漏了擴大 `ubuntu-lv`，執行 `sudo lvextend -r -l +100%FREE /dev/ubuntu-vg/ubuntu-lv` |

---

## 10. 限制

- Wi-Fi 比有線不穩定；NAS 以 `hard` 掛載，Wi-Fi 中斷時使用 NAS 的 Pod 會暫停到網路恢復。日後可改接網路線，將 `SERVER_LAN_IP` 改為有線網卡保留的 IP 並重新執行 `install-server.sh`。
- 238 GB 系統碟空間有限，Harbor 請設定 Tag 保留規則並定期 GC。
- 這是單機部署，硬體、網路或電源故障時所有服務都會中斷。
