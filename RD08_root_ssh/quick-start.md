# 快速开始

## 使用 AI Agent 工具

将项目克隆到本地，然后告诉 AI 助手：

> "帮我开启小米 BE6500 Pro 路由器的 root 权限"

AI 会读取文档并执行脚本，自动完成配置。

**支持的 AI 工具：** OpenCode、Trae、Workbuddy、GitHub Copilot、Claude、ChatGPT

---

## 手动操作（备选）

### 1. 确认固件版本

```bash
python RD08_root_ssh/scripts/probe_mpkg_rpc.py 192.168.31.1 38402 "id"
```

预期输出：`uid=0(root)`

### 2. 开启 SSH

```bash
python RD08_root_ssh/scripts/rd08_enable_ssh.py
```

### 3. 验证登录

```bash
ssh root@192.168.31.1
```

---

## 核心脚本

| 脚本 | 用途 |
|------|------|
| `rd08_enable_ssh.py` | 一键开启 root SSH（重启后重新运行） |
| `probe_mpkg_rpc.py` | 验证 38402 RPC 端口 |
| `test_ssh_auth.py` | SSH 连接问题排查 |

---

## 注意事项

- **固件版本：** 1.1.123（其他版本未测试）
- **重启失效：** SSH 配置不持久，重启后需重新运行脚本
- **安全：** 38402 RPC 仅 LAN 可达，建议配置 SSH 密钥认证
