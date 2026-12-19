# RD08 ShellCrash Tproxy 配置教程

> 适用设备：Xiaomi BE6500 Pro（RD08，192.168.31.1）· 固件 1.1.123
> 环境：Linux 5.4.213 aarch64 · ShellCrash 1.9.5beta4 + Mihomo Meta v1.19.35
> 说明：本文是**从零配置 / 恢复出厂或固件升级后重建**的完整教程；按顺序做完即可让 ShellCrash 以 Tproxy 模式稳定运行，并且全程不会断网失联。

---

## 一、原理与前提（先看懂这 3 点）

1. **Tproxy 依赖策略路由**：mangle `PREROUTING` 把非私网流量交给本机 `7893` 端口的 TPROXY listener，同时打 `fwmark 0x1ed4`，内核通过 `ip rule fwmark 0x1ed4 lookup 100` + `table 100 local default dev lo` 把包"收回本地"。
2. **必须关闭桥接层 netfilter 对 iptables 的调用**：

   ```sh
   net.bridge.bridge-nf-call-iptables  = 0
   net.bridge.bridge-nf-call-ip6tables = 0
   ```

   这两项为 `1` 时，客户端流量会在**桥接层**先过一次 iptables，TPROXY 虽然命中，但内核回 SYN-ACK 时要用原始目的 IP（如 `1.1.1.1`）当源地址做出口路由，而它不是本机地址 → 路由失败（`OutNoRoutes` / `ListenDrops` 增长），SYN-ACK 发不出去，表现为整屋断网。
   **这是小米高通 NSS/ECM 机型（BE6500 Pro、7000 等）跑 Tproxy 的唯一硬前提**，ShellCrash 官方的 `tproxyfix` 做的就是这件事。
3. **这两项会被开机脚本改回去**：`/etc/init.d/qca-nss-ecm` 每次开机都会把 `bridge-nf-call-iptables/ip6tables` 设回 `1`，所以必须同时改脚本和 `sysctl.d` 配置，否则重启后 Tproxy 又会断网。

---

## 二、准备工作

### 2.1 打开 root 与 SSH

- 用小米 38402 RPC 或已有 root 脚本开启 SSH。
- 本地登录命令（dropbear 只提供 `ssh-rsa` 主机密钥，需显式指定算法）：

```bash
ssh -i ~/.ssh/id_rsa_rd08 \
  -o IdentitiesOnly=yes -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no \
  -o HostKeyAlgorithms=+ssh-rsa -o PubkeyAcceptedKeyTypes=+ssh-rsa \
  root@192.168.31.1
```

> 操作路由器全程走局域网（LAN），ShellCrash 规则明确排除本机与私有地址，即使代理异常也不影响 SSH，这是不失联的基础。

### 2.2 确认 ShellCrash 数据目录完整

```sh
ls /data/other_vol/ShellCrash/
# 应包含 configs/ yamls/ starts/ start.sh menu.sh 等
```

恢复出厂后若只剩空壳，需要先重新安装/恢复 ShellCrash（数据目录 + 启动脚本）。

---

## 三、配置步骤

### 步骤 1：补齐开机启动钩子

恢复出厂后以下文件会全部丢失，**必须先补回**，否则既无法开机自启，也不会执行 `tproxyfix`：

1. `/data/shellcrash_init.sh`（ShellCrash 开机钩子，内含 `tproxyfix` / `autoSSH` / `auto_start`，权限 755）
2. `/etc/init.d/shellcrash`（来自 `/data/other_vol/ShellCrash/starts/shellcrash.procd`，权限 755）
3. 开启自启软链：

   ```sh
   /etc/init.d/shellcrash enable
   ls -l /etc/rc.d/S99shellcrash     # 应存在
   ```

4. `/etc/profile` 末尾追加：

   ```sh
   alias crash=" /data/other_vol/ShellCrash/menu.sh"
   export CRASHDIR="/data/other_vol/ShellCrash"
   ```

5. `/etc/config/firewall` 追加 include（让防火墙启动时也执行一次钩子）：

   ```text
   config include 'ShellCrash'
       option type 'script'
       option path '/data/shellcrash_init.sh'
       option enabled '1'
   ```

> `shellcrash_init.sh` 里的 `autoSSH()` 会在开机时拉起 dropbear，恢复出厂后 SSH 也能自动恢复，无需每次手动开。

### 步骤 2：永久关闭 bridge-nf 对 iptables 的调用

```sh
# 备份
cp -a /etc/init.d/qca-nss-ecm /etc/init.d/qca-nss-ecm.bak-shellcrash

# 注释掉 qca-nss-ecm 中把两项设回 1 的语句（sysctl 行 + 写 sysctl.d 的行）
grep -n 'bridge-nf-call' /etc/init.d/qca-nss-ecm
sed -i 's/^\([[:space:]]*sysctl -w net\.bridge\.bridge-nf-call-ip.*=1\)/#\1/' /etc/init.d/qca-nss-ecm
sed -i 's|^\([[:space:]]*echo .net\.bridge\.bridge-nf-call-ip.*=1. >> /etc/sysctl.d/qca-nss-ecm.conf\)|#\1|' /etc/init.d/qca-nss-ecm

# sysctl.d 里的默认值改成 0
sed -i 's/^net\.bridge\.bridge-nf-call-ip6tables=1/net.bridge.bridge-nf-call-ip6tables=0/' /etc/sysctl.d/qca-nss-ecm.conf
sed -i 's/^net\.bridge\.bridge-nf-call-iptables=1/net.bridge.bridge-nf-call-iptables=0/' /etc/sysctl.d/qca-nss-ecm.conf

# 当前生效值立即置 0
sysctl -w net.bridge.bridge-nf-call-iptables=0
sysctl -w net.bridge.bridge-nf-call-ip6tables=0
```

核对：

```sh
grep -n 'bridge-nf-call' /etc/init.d/qca-nss-ecm       # 设 1 的行应已注释
cat /etc/sysctl.d/qca-nss-ecm.conf                      # 两项均为 0
sysctl net.bridge.bridge-nf-call-iptables net.bridge.bridge-nf-call-ip6tables   # 0 / 0
```

### 步骤 3：写入 ShellCrash 的 Tproxy 配置

编辑 `/data/other_vol/ShellCrash/configs/ShellCrash.cfg`，关键项如下：

```ini
firewall_area=1
redir_mod=Tproxy
dns_mod=redir_host
common_ports=OFF
quic_rj=OFF
cn_ip_route=OFF
ipv6_redir=ON
start_old=ON
crashcore=meta
core_v=v1.19.35
```

mihomo 配置分两份（放在 `/data/other_vol/ShellCrash/yamls/`）：

- `user.yaml`：只放 dns、sniffer、profile 等覆写项（不要重复写 mixed-port 等主配置键）
- 主配置：节点、策略组、规则、rule-providers；**不要**手写 `tproxy-port`，监听端口由 ShellCrash 启动时注入（Tproxy 模式为 `7893`）

> 本地模板见 `configs/rd08-shellcrash-override.yaml` 与 `configs/rd08-mihomo-pure.yaml`（仓库 `.gitignore` 已排除 `configs/`，不会上传）。

### 步骤 4：部署自动回退保护脚本

把以下 3 个脚本放到 `/data/other_vol/ShellCrash/`（权限 755）：

| 脚本 | 作用 |
|---|---|
| `switch_tproxy.sh` | 带 45 秒 deadman 的安全切换：备份配置 → 改 `redir_mod=Tproxy` → 重启 → 未确认自动回退 |
| `force_redir.sh` | 一键强制回到 Redir 模式并重启 |
| `tproxy_guard.sh` | 秒级 deadman（`waitdeadline`）+ 每分钟健康检查（`minute`），异常自动回退 Redir |

恢复每分钟巡检（先确认 `crond` 在跑）：

```sh
crontab -l | grep TPROXY-GUARD || \
  (crontab -l 2>/dev/null; echo '* * * * * /bin/sh /data/other_vol/ShellCrash/tproxy_guard.sh minute #TPROXY-GUARD') | crontab -
```

### 步骤 5：切换到 Tproxy（短窗口，失败自动回退）

```sh
/bin/sh /data/other_vol/ShellCrash/switch_tproxy.sh 45
```

- 后台启动 45 秒 deadman：到点未确认 → 自动执行 `force_redir.sh` 回 Redir
- cron 每分钟巡检：连续 2 次异常也会自动回退
- **45 秒内**按步骤 6 验收，通过后立即确认：

```sh
touch /tmp/tproxy_confirmed
```

---

## 四、验收方法

### 4.1 设备侧

```sh
# 1) 守卫自检：期望 mode=Tproxy core=<pid> bad=[]
sh /data/other_vol/ShellCrash/tproxy_guard.sh check

# 2) bridge-nf 两项：期望 0 / 0
sysctl net.bridge.bridge-nf-call-iptables net.bridge.bridge-nf-call-ip6tables

# 3) 策略路由：期望 fwmark 0x1ed4 lookup 100 与 table 100 local default dev lo
ip rule | grep 1ed4
ip route show table 100

# 4) TPROXY 规则：期望 TCP/UDP TPROXY --on-port 7893 --tproxy-mark 0x1ed4/0xffffffff
iptables -t mangle -L shellcrash_mark -v -n | grep TPROXY

# 5) 端口：7890(mix) 7892(redir) 7893(tproxy) 1053(dns) 9999(API) 均在监听
netstat -lnt | grep -E ':(7890|7892|7893|1053|9999) '
```

### 4.2 客户端侧

```bash
curl -sS -m 6 -o /dev/null -w '%{http_code}\n' --noproxy '*' http://www.gstatic.com/generate_204   # 204
curl -sS -m 6 -o /dev/null -w '%{http_code}\n' --noproxy '*' http://www.baidu.com                   # 200
```

### 4.3 确认流量确实走了 TPROXY

在路由器上（`<secret>` 取自 `/tmp/ShellCrash/config.yaml` 或 `ShellCrash.cfg`）：

```sh
curl -s -H "Authorization: Bearer <secret>" http://127.0.0.1:9999/connections
# 客户端连接应出现 "type":"TProxy","inboundPort":"7893"
```

### 4.4 重启验证（可选，建议做一次）

```sh
sync; reboot
```

重启后逐项复查：

- `redir_mod=Tproxy` 自动保持，CrashCore 进程与 5 个端口正常
- `bridge-nf` 两项仍为 `0`（没有被 qca-nss-ecm 改回 1）
- `ip rule` / `table 100` / `shellcrash_mark` TPROXY 规则齐全
- `tproxy_guard.sh check` → `bad=[]`，cron `TPROXY-GUARD` 与 `crond` 在跑
- SSH 自动恢复；客户端 `gstatic` 204 / `baidu` 200；connections 显示 `TProxy/7893`

---

## 五、日常运维

| 操作 | 命令 |
|---|---|
| 查看当前状态 | `sh /data/other_vol/ShellCrash/tproxy_guard.sh check` |
| 手动切 Tproxy（带保护） | `/bin/sh /data/other_vol/ShellCrash/switch_tproxy.sh 45` |
| 切换后确认（防止回退） | `touch /tmp/tproxy_confirmed` |
| 立即强制回退 Redir | `/bin/sh /data/other_vol/ShellCrash/force_redir.sh` |
| 查看守卫日志 | `tail -20 /data/other_vol/ShellCrash/tproxy_guard.log` |

> `/tmp` 重启即清空；`/tmp/tproxy_arm`、`/tmp/tproxy_confirmed` 只在一次切换窗口内有效。

---

## 附一、当前生效文件清单（长期保留）

| 路径 | 作用 |
|---|---|
| `/data/other_vol/ShellCrash/configs/ShellCrash.cfg` | 主配置（`redir_mod=Tproxy` 等） |
| `/data/shellcrash_init.sh` | 开机钩子（`tproxyfix` / `autoSSH` / `auto_start`） |
| `/etc/init.d/shellcrash` + `/etc/rc.d/S99shellcrash` | 开机自启服务 |
| `/etc/profile` 末尾 | `alias crash` 与 `CRASHDIR` |
| `/etc/config/firewall` 的 `ShellCrash` include | 防火墙启动时执行钩子 |
| `/etc/init.d/qca-nss-ecm` | 已注释把 bridge-nf 设回 1 的语句 |
| `/etc/sysctl.d/qca-nss-ecm.conf` | bridge-nf 两项为 0 |
| `switch_tproxy.sh` / `force_redir.sh` / `tproxy_guard.sh` | 安全切换与自动回退 |
| crontab `#TPROXY-GUARD` 行 | 每分钟健康巡检 |

## 附二、常见问题

**Q1：切到 Tproxy 后整屋断网，怎么判断是不是 bridge-nf 的问题？**

```sh
sysctl net.bridge.bridge-nf-call-iptables net.bridge.bridge-nf-call-ip6tables
```

有任意一项为 `1`，就先按步骤 2 全部改成 `0` 再切；两项都为 `0` 仍不通，再看下一题。
应急回退：SSH 上执行 `/bin/sh /data/other_vol/ShellCrash/force_redir.sh`，或等待 deadman / cron 自动回退。

**Q2：`http://1.1.1.1/`、`https://1.1.1.1/` 超时，是 TPROXY 没通吗？**

不是。请求已经进入 mihomo，超时来自节点或目标站点侧，**不能拿 1.1.1.1 当判据**；请用 `gstatic 204` / `baidu 200` 以及 connections 中的 `type:TProxy` 验收。

**Q3：为什么 `/etc/init.d/qca-nss-ecm` 必须改？**

该脚本每次开机都会把 `bridge-nf-call-iptables/ip6tables` 写回 `1`（既 `sysctl -w` 又写进 `/etc/sysctl.d/qca-nss-ecm.conf`）。只改运行时值不改脚本，重启后 Tproxy 会再次断网。

**Q4：重启后 Tproxy 失效，应核对什么？**

依次检查：`redir_mod` 是否还是 `Tproxy`；`/data/shellcrash_init.sh`、`/etc/init.d/shellcrash`、S99 软链、firewall include、`/etc/profile` 是否存在；`bridge-nf` 是否被改回 `1`；crond 与 `#TPROXY-GUARD` 是否在跑。

**Q5：IPv6 会影响 Tproxy 吗？**

不影响。`ipv6_redir=ON` 时 ShellCrash 会增加 `ip -6 rule fwmark 0x1ed4 table 101` 与 `ip -6 route local default dev lo table 101`，Tproxy 在 IPv4/IPv6 下均按同一套机制工作。

**Q6：为什么不能用 `-m socket -j DIVERT` 做分流？**

SYN 阶段连接尚未建立，`xt_socket` 查不到对应的透明 socket，规则不会命中；TPROXY 自身已能完成 listener 匹配，无需额外 DIVERT 链。

**Q7：能不能用 `ip addr add 1.1.1.1/32 dev lo` 之类的方法绕过？**

不要。那是把目标地址伪装成本地地址的临时 hack，只对单个 IP 有效且掩盖真正根因（bridge-nf）。正确做法就是步骤 2。

**Q8：`/usr/lib/iptables/libxt_TPROXY.so` 缺失怎么办？**

本机自带该库；若遇到其他固件缺失（ShellCrash issue #1279），需把 `libxt_TPROXY.so` 放到 `/data/ShellCrash/xtlib/` 并让 ShellCrash 设置 `XTABLES_LIBDIR` 指向它。

---

## 附三、恢复出厂 / 固件升级后的重建顺序

1. 开 root / SSH（38402 RPC 或 root 脚本）
2. 恢复 `/data/other_vol/ShellCrash` 数据目录与 `configs/`、`yamls/`
3. 补齐步骤 1 的开机钩子（`shellcrash_init.sh`、`/etc/init.d/shellcrash` + enable、profile、firewall include）
4. 执行步骤 2 关闭 bridge-nf 并修改 `qca-nss-ecm`
5. 放回 3 个保护脚本，恢复 crontab `#TPROXY-GUARD`
6. 执行步骤 5 切换（45 秒窗口）→ 按第四节验收 → `touch /tmp/tproxy_confirmed`
7. 择机重启一次，按 4.4 复查持久化
