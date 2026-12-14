# 快速开始

告诉 AI 助手仓库地址：
```
https://github.com/mitcehub/XIAOMI-BE6500pro-Root
```

AI 会自动开启 root 权限。可能需要路由器登录密码。

---

## 手动操作

```bash
# 1. 验证 RPC
python RD08_root_ssh/scripts/probe_mpkg_rpc.py 192.168.31.1 38402 "id"

# 2. 开启 SSH
python RD08_root_ssh/scripts/rd08_enable_ssh.py

# 3. 登录
ssh root@192.168.31.1
```

---

## 注意

- 固件版本：1.1.123
- 重启失效：需重新运行脚本
- 38402 仅 LAN 可达