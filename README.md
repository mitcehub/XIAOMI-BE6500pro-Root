# BE6500 Pro（RD08）系统记录

小米 RD08 / BE6500 Pro，原厂 1.1.123。

## 快速开始

**最简单的方式：** 将这个仓库地址告诉你的 AI 编程助手：

> https://github.com/mitcehub/XIAOMI-BE6500pro-Root

AI 会克隆项目、阅读文档、执行脚本，自动开启 root 权限。

**测试基准：** 固件 1.1.123（其他版本未测试）

---

## 项目结构

```text
BE6500Pro/
├─ README.md
├─ firmware/miwifi_rd08_all_10c3b_1.1.123.bin
├─ flashing/MIWIFIRepairTool.x86.exe + DLLs
└─ RD08_root_ssh/
    ├─ quick-start.md              # AI 助手快速开始
    ├─ firmware-compatibility.md   # 固件版本说明
    ├─ 00-速览与附录.md            # 系统记录总览
    ├─ 01-设备与root远程登录.md    # §1 root/SSH 配置
    ├─ 02-平台与软件兼容性.md      # §2 平台/ABI/内核
    ├─ 03-文件系统与存储.md        # §3 存储/挂载
    ├─ 04-防火墙与网络加速.md      # §4-6 防火墙/网络
    ├─ 05-服务启动与系统升级.md    # §7/9 服务/升级
    ├─ 06-安全审计与结论.md        # §10-11 安全/结论
    └─ scripts/
        ├─ rd08_enable_ssh.py      # ★ 一键开启 root SSH
        ├─ probe_mpkg_rpc.py       # RPC 探测
        └─ test_ssh_auth.py        # 认证排查
```

---

## 常用命令

```powershell
# 登录
ssh rd08

# 重启后恢复 SSH
python "RD08_root_ssh\scripts\rd08_enable_ssh.py"

# 验证 RPC
python "RD08_root_ssh\scripts\probe_mpkg_rpc.py" 192.168.31.1 38402 "id"
```

---

## 回滚

1. 运行 `flashing\MIWIFIRepairTool.x86.exe`
2. 选择 `firmware\miwifi_rd08_all_10c3b_1.1.123.bin`
3. 路由器断电 → 按住 Reset → 通电 → 闪烁后松开
4. 等待 TFTP 传输完成（3-5 分钟）
5. 访问 `http://192.168.31.1:8080` 重新配置

---

## 关键信息

- **Root 入口：** 38402 RPC（无认证，仅 LAN）
- **SSH：** 手动启动 dropbear，重启后失效
- **安全启动：** 已启用，不能改固件
- **存储：** `/data/other` 和 `/data/other_vol` 共享 UBI 池
