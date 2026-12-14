# 快速开始：使用 AI Agent 工具开启 Root

## 🤖 使用 AI 编程助手

你可以通过常见的 AI 编程助手工具（如 **OpenCode**、**Trae**、**Workbuddy** 等）来自动开启路由器的 root 权限。

### 使用方法

只需告诉 AI 助手：

> "帮我开启小米 BE6500 Pro 路由器的 root 权限并配置 SSH"

AI 助手会：
1. 分析当前目录的文件结构
2. 读取相关文档（`RD08_root_ssh/` 下的 markdown 文件）
3. 执行必要的脚本（`rd08_enable_ssh.py` 等）
4. 验证 SSH 连接是否成功

### 可用的 AI 工具

- **OpenCode** - https://github.com/sst/opencode
- **Trae** - AI 编程助手
- **Workbuddy** - AI 工作助手
- **GitHub Copilot** - 可以解释脚本用途
- **Claude** / **ChatGPT** - 可以提供操作指导

### 示例对话

```
你：帮我开启路由器的 root 权限

AI：我看到这是一个小米 BE6500 Pro 路由器的项目。根据文档，
    我可以通过 38402 端口的 RPC 接口来开启 root 权限。
    
    我来执行以下脚本：
    python RD08_root_ssh/scripts/rd08_enable_ssh.py
    
    [执行脚本并验证]
    
    ✅ Root 权限已开启，SSH 配置完成。
    现在你可以使用以下命令登录：
    ssh root@192.168.31.1
```

## 📋 手动操作步骤

如果你想手动操作，请按以下步骤：

### 步骤 1：确认设备连接

确保路由器已连接电源并正常工作，PC 与路由器在同一局域网内。

### 步骤 2：检查固件版本

```bash
# 方法 A：通过 Web 界面（192.168.31.1）
# 常用设置 → 系统状态 → 固件版本

# 方法 B：通过 RPC 探测（推荐）
python RD08_root_ssh/scripts/probe_mpkg_rpc.py 192.168.31.1 38402 "id"
```

**预期输出：** `uid=0(root)` - 确认 RPC 端口可用

### 步骤 3：开启 SSH（一键脚本）

```bash
# 在 PC 上执行（需要 Python 3.6+）
python RD08_root_ssh/scripts/rd08_enable_ssh.py
```

这个脚本会：
- ✅ 通过 38402 RPC 接口连接路由器
- ✅ 生成 SSH host key
- ✅ 配置 dropbear 服务
- ✅ 上传你的公钥（如果提供了）
- ✅ 验证 SSH 连接

### 步骤 4：验证登录

```bash
# 测试 SSH 连接
ssh root@192.168.31.1

# 或者使用简化的 SSH 配置
ssh rd08  # 如果使用 ~/.ssh/config 配置
```

## 🔧 脚本说明

### 核心脚本

| 脚本 | 用途 | 何时使用 |
|------|------|----------|
| `rd08_enable_ssh.py` | PC 端一键恢复 SSH | 首次配置或重启后 |
| `rd08_enable_ssh.sh` | 设备侧恢复脚本 | 通过 SSH 登录后执行 |
| `probe_mpkg_rpc.py` | 只读 RPC 探测 | 验证 38402 端口 |
| `test_ssh_auth.py` | SSH 认证排查 | 调试连接问题 |

### 辅助脚本

| 脚本 | 用途 |
|------|------|
| `ensure_ssh.sh` | 确保 SSH 服务运行 |
| `rd08_cleanup_dup.sh` | 清理重复配置 |
| `rd08_fix_dns6.sh` | 修复 IPv6 DNS |
| `rd08_install_core.sh` | 安装核心工具 |
| `rd08_install_zashboard.sh` | 安装 Web 仪表盘 |
| `rd08_set_tproxy.sh` | 配置 TPROXY 透明代理 |
| `rd08_shellcrash_boot.sh` | ShellCrash 启动脚本 |
| `rd08_start_pure.sh` | 纯净模式启动 |
| `rd08_start_tproxy.sh` | TPROXY 模式启动 |
| `rd08_test_proxy.sh` | 测试代理连接 |

## 🎯 AI Agent 工具能帮你做什么

告诉 AI 助手你想要什么，例如：

### 场景 1：首次配置
```
"我刚买了小米 BE6500 Pro，帮我开启 root 和 SSH"
```

AI 会：运行 `rd08_enable_ssh.py`，验证连接，提供登录信息

### 场景 2：重启后恢复
```
"路由器重启了，SSH 连不上了，帮我恢复"
```

AI 会：重新运行 `rd08_enable_ssh.py`，检查服务状态

### 场景 3：故障排查
```
"SSH 连接被拒绝了，帮我排查问题"
```

AI 会：运行 `test_ssh_auth.py`，检查防火墙规则，查看日志

### 场景 4：自定义配置
```
"帮我配置一个代理服务器，使用透明代理模式"
```

AI 会：运行 `rd08_set_tproxy.sh` 和 `rd08_start_tproxy.sh`

## 📖 相关文档

- **完整文档：** `00-速览与附录.md` - 系统记录和深度审计
- **固件兼容性：** `firmware-compatibility.md` - 版本说明
- **设备详情：** `01-设备与root远程登录.md` - 完整配置指南

## ⚠️ 注意事项

1. **固件版本：** 当前配置基于 **1.1.123** 版本测试
2. **网络环境：** 38402 RPC 仅在 LAN 可达，WAN 被防火墙阻止
3. **持久性：** SSH 配置重启后不自动保持，需要重新运行脚本
4. **安全：** 建议配置 SSH 密钥认证，避免使用密码

## 🔗 快速链接

- [GitHub 仓库](https://github.com/mitcehub/XIAOMI-BE6500pro-Root)
- [固件下载](firmware/miwifi_rd08_all_10c3b_1.1.123.bin)
- [刷机工具](flashing/MIWIFIRepairTool.x86.exe)

---

**提示：** 将这个项目克隆到本地后，直接告诉你的 AI 助手"帮我配置这个路由器"，它会自动完成所有步骤！
