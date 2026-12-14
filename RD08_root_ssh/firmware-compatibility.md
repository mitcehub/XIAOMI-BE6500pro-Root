# 固件版本兼容性

## 测试基准

**固件版本：** 1.1.123  
**文件名：** `miwifi_rd08_all_10c3b_1.1.123.bin`  
**设备：** 小米 BE6500 Pro (RD08)

其他固件版本**未测试**。

---

## 检查当前版本

### 方法 1：Web 界面

登录 `192.168.31.1` → 常用设置 → 系统状态 → 固件版本

### 方法 2：RPC 探测

```bash
python RD08_root_ssh/scripts/probe_mpkg_rpc.py 192.168.31.1 38402 "id"
```

---

## 版本差异点

不同固件可能在以下方面不同：

- 端口配置（38402、SSH 22、Web 80/443/8080）
- 软件包版本（OpenWrt、musl、BusyBox）
- 系统服务架构（procd 脚本路径）
- 安全启动配置

---

## 回滚方案

使用 `flashing/MIWIFIRepairTool.x86.exe` 刷入 `firmware/miwifi_rd08_all_10c3b_1.1.123.bin`

具体步骤见主 README 的"回滚"章节。
