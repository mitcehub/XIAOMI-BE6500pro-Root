# BE6500 Pro（RD08）Root 方案

本项目记录了小米 BE6500 Pro 路由器的 root 开启方式和配套脚本工具。

## 使用方式

如果你也想 root 你的小米路由器，将本项目地址复制给你的 AI 编程工具：

```
https://github.com/mitcehub/XIAOMI-BE6500pro-Root
```

告诉它："我想 root 我的路由器"，它会自动：
- 克隆项目
- 阅读文档和脚本
- 通过 38402 RPC 接口开启 root
- 配置 SSH 访问

**注意：** 可能需要提供路由器登录密码。

---

## 项目内容

- **固件：** miwifi_rd08_all_10c3b_1.1.123.bin
- **刷机工具：** MIWIFIRepairTool.x86.exe
- **核心脚本：** rd08_enable_ssh.py（一键开启 root SSH）
- **系统文档：** 深度审计报告（平台、网络、存储、安全等）
- **ShellCrash Tproxy 配置教程：** [RD08_root_ssh/07-ShellCrash-Tproxy配置.md](RD08_root_ssh/07-ShellCrash-Tproxy配置.md) — 从零配置 / 恢复出厂后重建 Tproxy 的完整步骤、验收方法与常见问题
- **ShellCrash 切换 meow 内核教程：** [RD08_root_ssh/08-ShellCrash-切换meow内核.md](RD08_root_ssh/08-ShellCrash-切换meow内核.md) — ShellCrash 外壳保留、仅把内核换成 meow-rs，带 120s deadman 自动回退与重启自愈（配套脚本见 `RD08_root_ssh/meow-mode/`）

---

## 核心信息

- **固件版本：** 1.1.123（其他版本未测试）
- **Root 入口：** 38402 RPC（无认证，仅 LAN 可达）
- **SSH：** 手动启动，重启后需重新运行脚本
- **回滚：** 使用刷机工具重新刷入固件即可
