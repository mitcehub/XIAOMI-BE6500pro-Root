# 快速开始

## 使用 AI Agent 工具

将这个仓库地址告诉 AI 助手：

```
https://github.com/mitcehub/XIAOMI-BE6500pro-Root
```

AI 会克隆项目、阅读文档、执行脚本，自动开启 root 权限。

**支持：** OpenCode、Trae、Workbuddy、GitHub Copilot、Claude、ChatGPT

---

## 手动操作

### 1. 验证 RPC

```bash
python RD08_root_ssh/scripts/probe_mpkg_rpc.py 192.168.31.1 38402 "id"
```

预期输出：`uid=0(root)`

### 2. 开启 SSH

```bash
python RD08_root_ssh/scripts/rd08_enable_ssh.py
```

### 3. 登录

```bash
ssh root@192.168.31.1
```

---

## 核心脚本

| 脚本 | 用途 |
|------|------|
| `rd08_enable_ssh.py` | 一键开启 root SSH |
| `probe_mpkg_rpc.py` | 验证 38402 RPC |
| `test_ssh_auth.py` | SSH 问题排查 |

---

## 注意

- 固件版本：1.1.123（其他未测试）
- 重启失效：需重新运行脚本
- 安全：38402 仅 LAN 可达
