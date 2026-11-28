# JCG Q20 (pb-boot) Padavan 4.4 云编译工程

基于 [`mjl371/padavan-4.4`](https://github.com/mjl371/padavan-4.4) 并自动同步合并上游 [`MeIsReallyBa/padavan-4.4`](https://github.com/MeIsReallyBa/padavan-4.4) 修复的 **捷稀 JCG Q20（MT7621 + MT7915 DBDC Wi-Fi 6）** Padavan `4.4.198` 云编译仓库。

## 核心特性

- **原生兼容 `pb-boot`（pdboot）直刷**：保留适配 `pb-boot` 的 NAND 分区表（`CFG_Bdata` `0x80000`、`firmware` 起始 `0x200000` / 上限 `24 MiB`、`Config` `0x1a00000`、`Storage` `0x1a80000`、`RWFS` `0x1e80000`），编译阶段自动强校验 `.trx` 体积 `< 24 MiB`。
- **原厂默认主频（不超频 CPU）**：强制 `CONFIG_FIRMWARE_INCLUDE_OC=n` 并校验内核不含 `CONFIG_MT7621_OC`，保持 MT7621 原生 `880 MHz` 长期稳定低温运行。
- **合并上游与构建修复**：
  - 编译时自动拉取并合并 `MeIsReallyBa/padavan-4.4` 最新提交；
  - 集成 Ubuntu 24.04 / GCC 13+ 宿主构建修复（`mksquashfs` 信号处理函数签名与 `-fcommon`）；
  - 修复 `build_firmware_modify` 覆盖模板配置、`CONFIG_NF_CONNTRACK_EVENTS` 依赖及 `sqm-qos` 默认脚本名（`simple.qos`）与 `runmode` 兜底问题。
- **内置四大核心功能插件**：
  1. **QoS（硬件 QDMA QoS + SQM QoS）**：开启内核 QoS 调度/分类模块、`IFB`/`IMQ`、`iproute2` `tc` 以及 `SQM QoS`（支持 `CAKE` / `fq_codel` 与 MT7621 硬件 QDMA 限速，网页路径：**高级设置 -> QoS限速**）。
  2. **SSH（OpenSSH + SFTP）**：内置完整版 `OpenSSH`（`sshd`、`ssh`、`scp`、`ssh-keygen`）与 `sftp-server`（网页路径：**高级设置 -> 系统管理 -> 服务**）。
  3. **完整版 `wpa_supplicant`**：移除上游精简版的所有 `CONFIG_NO_*` 裁剪项，完整编译安装 `/usr/sbin/wpa_supplicant`、`/usr/sbin/wpa_cli`、`/usr/sbin/wpa_passphrase`，支持 `wired` / `wext` 驱动、完整 WPA/WPA2/802.11w/802.11r/WPS、OpenSSL `PKCS12`/TLSv1.2 及全套 EAP 认证（`EAP-TLS`、`EAP-PEAP`、`EAP-TTLS`、`EAP-FAST`、`EAP-MSCHAPV2`、`EAP-MD5`、`EAP-GTC`、`EAP-PWD`、`EAP-LEAP` 等）。
  4. **Cloudflared（Cloudflare Tunnel）**：每次构建从官方 [`cloudflare/cloudflared`](https://github.com/cloudflare/cloudflared) 最新 Release 源码交叉编译 `linux/mipsle`（`GOMIPS=softfloat`）并通过 `qemu-mipsel-static` 运行自检，内置于 `/usr/bin/cloudflared`；同时集成 Padavan 原生网页后台（**高级设置 -> 内网穿透 -> Cloudflared**），日志写往内存 `/tmp/cloudflared.log`，零 NAND 闪存磨损。

## 刷入说明（pb-boot）

1. 在 [Releases](../../releases) 下载最新 `JCG-Q20_pb-boot_padavan-4.4_YYYYMMDD.trx` 并核对 `sha256sums.txt` / `md5sums.txt`。
2. 路由器断电，按住 `Reset` 键通电约 5 秒松开，电脑浏览器访问 `http://192.168.1.1` 进入 `pb-boot` 恢复界面。
3. 选择 `.trx` 固件上传刷入，等待自动重启（Padavan 默认后台通常为 `192.168.2.1` 或 `192.168.123.1`，默认账号密码 `admin` / `admin`）。
4. 若从其他固件（如 OpenWrt / ImmortalWrt）切回 Padavan，刷入启动后建议在 **系统管理 -> 配置管理** 执行一次恢复出厂设置（重置 NVRAM 与 `/etc/storage`）。

## 云编译触发方式

本仓库遵循云编译规范，仅支持手动触发（`workflow_dispatch`），每次发布新版本后自动清理旧 Release，仅保留最新一份固件产物：

```bash
# 快速预检（验证 cloudflared 交叉编译、上游合并与补丁语法）
gh workflow run build-jcg-q20.yml -f operation=preflight

# 完整编译并发布最新 Release
gh workflow run build-jcg-q20.yml -f operation=build -f publish_release=true
```
