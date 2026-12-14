# BE6500 Pro（RD08）系统记录

小米 RD08 / BE6500 Pro，原厂 1.1.123，未降级、未改固件、未动 Bootloader。

## 🚀 快速开始：使用 AI 助手开启 Root

**最简单的方式：** 将这个仓库克隆到本地，然后告诉你的 AI 编程助手：

> "帮我开启小米 BE6500 Pro 路由器的 root 权限"

AI 助手会自动：
- ✅ 分析项目结构
- ✅ 读取相关文档
- ✅ 执行配置脚本（通过 38402 RPC 接口）
- ✅ 验证 SSH 连接

**支持的 AI 工具：**
- OpenCode
- Trae
- Workbuddy
- GitHub Copilot
- Claude / ChatGPT

**详细指南：** [快速开始指南](RD08_root_ssh/quick-start.md)

---

## 📦 项目内容

本仓库包含：
- **系统记录文档** - 深度审计报告（root、平台、网络、防火墙、存储等）
- **自动化脚本** - 一键开启 root 和 SSH
- **回滚资源** - 固件文件和刷机工具

记录按主题拆为 1 份总览 + 6 份正文 + 2 份指南（快速开始、固件兼容性），各节编号（§1–§11）沿用原文，便于交叉引用。

**测试基准：** 小米 BE6500 Pro (RD08) 固件版本 **1.1.123** (`miwifi_rd08_all_10c3b_1.1.123.bin`)  
其他固件版本未测试，详见 [固件版本兼容性说明](RD08_root_ssh/firmware-compatibility.md)。

## 目录结构

```text
BE6500Pro/
├─ README.md                     本文件（导航 + 常用操作）
├─ firmware/
│   └─ miwifi_rd08_all_10c3b_1.1.123.bin    当前设备固件（回滚用）
├─ flashing/
│   └─ MIWIFIRepairTool.x86.exe + 4 个 DLL   救砖/刷机工具
└─ RD08_root_ssh/
    ├─ quick-start.md                    ★ AI 助手快速开始指南
    ├─ firmware-compatibility.md         ★ 固件版本兼容性说明
    ├─ 00-速览与附录.md                  ★ 系统记录总览
    ├─ 01-设备与root远程登录.md          §1 设备身份、38402 入口、SSH、刷机回滚、故障排查
    ├─ 02-平台与软件兼容性.md            §2 平台/ABI/内核 + §8 musl/opkg/kmod
    ├─ 03-文件系统与存储.md              §3 挂载表、共享 UBI 池、配额与推荐目录
    ├─ 04-防火墙与网络加速.md            §4 防火墙 + §5 网络架构 + §6 NSS/ECM
    ├─ 05-服务启动与系统升级.md          §7 procd/启动时序 + §9 A/B 升级与持久性
    ├─ 06-安全审计与结论.md              §10 安全审计 + §11 最终结论
    └─ scripts/
        ├─ rd08_enable_ssh.py           ★ 一键开启 root SSH
        ├─ rd08_enable_ssh.sh           设备侧恢复脚本源码
        ├─ probe_mpkg_rpc.py            只读 RPC 探测
        └─ test_ssh_auth.py             SSH 认证排查用
```

## 文档索引

### 快速开始
| 文件 | 内容 |
| --- | --- |
| [快速开始指南](RD08_root_ssh/quick-start.md) | **推荐：**使用 AI 助手开启 root，手动操作步骤 |
| [固件版本兼容性](RD08_root_ssh/firmware-compatibility.md) | 测试基准版本、兼容性注意事项、版本检查方法 |

### 系统记录文档
| 文件 | 内容 | 对应原章节 |
| --- | --- | --- |
| [00-速览与附录](RD08_root_ssh/00-速览与附录.md) | 一页结论表、证据命令清单、脚本清单 | §0、附录 A/B |
| [01-设备与root远程登录](RD08_root_ssh/01-设备与root远程登录.md) | 设备身份、安全启动、38402 RPC、SSH 启用与恢复、刷机回滚、故障排查 | §1 |
| [02-平台与软件兼容性](RD08_root_ssh/02-平台与软件兼容性.md) | OpenWrt 定制程度、ABI、内核、工具清单；musl/静态二进制/opkg/kmod | §2、§8 |
| [03-文件系统与存储](RD08_root_ssh/03-文件系统与存储.md) | 挂载表、共享 UBI 池、配额与清理、可部署目录 | §3 |
| [04-防火墙与网络加速](RD08_root_ssh/04-防火墙与网络加速.md) | 四表规则树、私有链、fw3；接口/桥/VLAN/路由/conntrack；NSS/ECM | §4、§5、§6 |
| [05-服务启动与系统升级](RD08_root_ssh/05-服务启动与系统升级.md) | procd、rc.d、`/data` 时序、cron；A/B、OTA 清理、格式化机制 | §7、§9 |
| [06-安全审计与结论](RD08_root_ssh/06-安全审计与结论.md) | 端口-进程表、认证、SSH、38402 红线；可用/禁区/待验证 | §10、§11 |

## 常用操作

```powershell
# 登录 root
ssh rd08

# 路由器重启后恢复 SSH（走 miio_mpkg 的 38402 RPC，不需要先有 SSH）
python "RD08_root_ssh\scripts\rd08_enable_ssh.py"

# 只读探测
python "RD08_root_ssh\scripts\probe_mpkg_rpc.py" 192.168.31.1 38402 "id"
```

## 回滚：重新刷回 1.1.123

1. 双击 `flashing\MIWIFIRepairTool.x86.exe`（UAC 允许）。
2. 选「本地上传」→ 浏览选择 `firmware\miwifi_rd08_all_10c3b_1.1.123.bin`。
3. 网卡选接路由器的以太网口，下一步。
4. 路由器断电 → 按住 Reset → 通电 → 指示灯闪烁 → 松开 Reset。
5. 等 TFTP 传输完成（约 83.6 MB）并自动重启（3~5 分钟）。
6. 浏览器打开 `http://192.168.31.1:8080`，重新走设置向导。

注意：刷机会恢复出厂，`/data/ssh`（host key、公钥、恢复脚本）会一并丢失，
刷完后需要重新执行一次首次流程（见 01 文档 §1.3.5）。

## 关键结论

- 安全启动已启用（`/proc/xiaoqiang/secboot_enable=1`）；本次没有改固件、没碰 Bootloader。
- root 入口是 `miio_mpkg` 的 `0.0.0.0:38402` 无认证 RPC（`_local.mpm_exec` → `popen()` → root），
  与 `nvram ssh_en`、`CHANNEL` 无关，这两个开关只限制原厂 dropbear 启动脚本。
- SSH 是手动拉起 dropbear（host key 与公钥放 `/data/ssh`），重启不自启，一键脚本恢复。
- 38402 仅 LAN 可达，WAN v4/v6 均被 `zone_wan_src_REJECT` 挡住（实测），风险范围是同 LAN 设备。
- AP 模式手机没网的根因是 Wi-Fi 白名单只放行 PC 的 MAC（`wifiwlist`），已关闭并备份。

## 深度审计要点（详见 [03](RD08_root_ssh/03-文件系统与存储.md)、[04](RD08_root_ssh/04-防火墙与网络加速.md)、[05](RD08_root_ssh/05-服务启动与系统升级.md)）

- `/data/other`（151 MB）与 `/data/other_vol`（139.8 MB 空闲）**共享同一个 UBI28 池**，可用空间不能相加；
  日志 `/data/usr/log` 也在同一池。
- 停 `miot_central` 容器会触发 `02_check_central.sh` → 重启 → `40_do_mount_extra_mtds`
  **格式化 other 分区**（Docker 与自定义数据全丢）。Docker 是红线。
- 防火墙为 iptables-legacy + fw3；`FORWARD --physdev-is-bridged ACCEPT` 让桥接流量绕过 zone；
  IPv4 无策略路由（mwan3 未真正启用）。
- 启动钩子只有 `/etc/crontabs` 持久（`/etc` 是 ramfs）；推荐应用根 `/data/other/opt`。
- ECM 硬件加速已生效（`accelerated_count=288`），tcpdump 在 `br-lan` 会漏抓已加速流。
