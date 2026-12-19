# RD08 ShellCrash Tproxy 配置与踩坑记录

> 记录时间：2026-12-19 · 设备：Xiaomi BE6500 Pro（RD08，192.168.31.1）· 固件 1.1.123
> 内核：Linux 5.4.213 aarch64 · ShellCrash 1.9.5beta4 + Mihomo Meta v1.19.35
> 目的：**避免 Tproxy 再次断网**；恢复出厂、固件升级、重启后照本文核对即可。

## 0. 一句话结论

Tproxy 不通不是 ShellCrash 配置错误，而是 **恢复出厂后 ShellCrash 的开机钩子丢失**：

1. `/data/shellcrash_init.sh`、`/etc/init.d/shellcrash`、防火墙 include 被清空；
2. ShellCrash 自带的小米 Tproxy 修复 `tproxyfix` 从未执行；
3. 高通 NSS/ECM 的 `/etc/init.d/qca-nss-ecm` 在开机时把
   `net.bridge.bridge-nf-call-iptables` / `ip6tables` 设回 `1`；
4. 桥接层 netfilter 先在 bridge 层命中 TPROXY，内核回 SYN-ACK 时以原始目的 IP
   （如 `1.1.1.1`）作为源地址做出口路由，该 IP 不是本机地址 → `OutNoRoutes` / `ListenDrops`
   增长，SYN-ACK 发不出去，客户端断网。

**核心修复只有一条**（其余都是持久化和回退保护）：

```sh
sysctl -w net.bridge.bridge-nf-call-iptables=0
sysctl -w net.bridge.bridge-nf-call-ip6tables=0
```

## 1. 正常状态核对（重启后应保持）

`/data/other_vol/ShellCrash/configs/ShellCrash.cfg` 关键项：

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

运行时状态：

- CrashCore 主进程运行，监听 `7890`(mix) / `7892`(redir) / `7893`(tproxy) / `1053`(dns) / `9999`(API)
- `net.bridge.bridge-nf-call-iptables`、`net.bridge.bridge-nf-call-ip6tables` 均为 `0`
- `ip rule` 有 `fwmark 0x1ed4 lookup 100`；`ip route show table 100` 为 `local default dev lo`
- `iptables -t mangle -S shellcrash_mark` 有
  `TPROXY --on-port 7893 --tproxy-mark 0x1ed4/0xffffffff`（`192.168.31.0/24`、`192.168.1.0/24` 的 TCP/UDP）
- `tproxy_guard.sh check` → `mode=Tproxy core=<pid> bad=[]`
- 客户端：`http://www.gstatic.com/generate_204` → 204，`http://www.baidu.com` → 200
- mihomo `/connections` 中客户端连接为 `"type":"TProxy","inboundPort":"7893"`

> `http://1.1.1.1/`、`https://1.1.1.1/` 经代理超时/空响应是节点或目标侧问题（请求已进入 mihomo），
> **不能拿它当 TPROXY 是否通的判据**。

## 2. 必须长期保留的文件与设置

| 路径 | 作用 |
|---|---|
| `/data/other_vol/ShellCrash/configs/ShellCrash.cfg` | 主配置：`firewall_area=1`、`redir_mod=Tproxy`、`dns_mod=redir_host`、`ipv6_redir=ON`、`start_old=ON` |
| `/data/shellcrash_init.sh` | ShellCrash 开机钩子（含 `tproxyfix` / `autoSSH` / `auto_start`），755 |
| `/etc/init.d/shellcrash` | procd 服务脚本（来自 `starts/shellcrash.procd`），755，已 enable |
| `/etc/rc.d/S99shellcrash` | 开机启动软链 → `../init.d/shellcrash` |
| `/etc/profile` 末尾 | `alias crash=" /data/other_vol/ShellCrash/menu.sh"` + `export CRASHDIR="/data/other_vol/ShellCrash"` |
| `/etc/config/firewall` | `config include 'ShellCrash'`：`type=script`、`path=/data/shellcrash_init.sh`、`enabled=1` |
| `/etc/init.d/qca-nss-ecm` | **关键**：把 bridge-nf 设回 1 的 4 行已注释（100/101、175/176 行）；110/111 行为 `=0` |
| `/etc/sysctl.d/qca-nss-ecm.conf` | `net.bridge.bridge-nf-call-ip6tables=0`、`net.bridge.bridge-nf-call-iptables=0` |
| `/data/other_vol/ShellCrash/switch_tproxy.sh` | 带 45s deadman 的切换脚本 |
| `/data/other_vol/ShellCrash/force_redir.sh` | 一键强制回退 Redir |
| `/data/other_vol/ShellCrash/tproxy_guard.sh` | 秒级 deadman + 每分钟健康检查，异常自动回退 Redir |
| crontab | `* * * * * /bin/sh /data/other_vol/ShellCrash/tproxy_guard.sh minute #TPROXY-GUARD`（另有 ShellCrash 自带 `start_legacy_wd.sh shellcrash`） |

确认命令：

```sh
grep -n 'bridge-nf-call' /etc/init.d/qca-nss-ecm
# 期望：100/101/175/176 行被注释；110/111 行为 =0；206/207 行是删除 =1 的 sed
grep -n 'bridge-nf-call' /etc/sysctl.d/qca-nss-ecm.conf   # 两项均为 0
```

## 3. 安全操作：切换 / 回退 / 验收

### 3.1 通道保障（不会失联）

- 操作路由器走 **LAN**：SSH 直连 `192.168.31.1:22` 或小米 38402 RPC；ShellCrash 排除本机与私有地址
  （`HOST_IP`、`RESERVED_IP` RETURN），`fwmark` 只作用于非私有目标，代理挂了 LAN 仍可达。
- 本机 SSH 私钥 `~/.ssh/id_rsa_rd08`；dropbear 只提供 `ssh-rsa` 主机密钥，需显式带算法：

```bash
ssh -i ~/.ssh/id_rsa_rd08 \
  -o IdentitiesOnly=yes -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no \
  -o HostKeyAlgorithms=+ssh-rsa -o PubkeyAcceptedKeyTypes=+ssh-rsa \
  root@192.168.31.1
```

- 恢复出厂后 SSH 默认不自启；`shellcrash_init.sh` 的 `autoSSH()` 会在开机时拉起 dropbear
  （2026-12-19 重启实测自动恢复）；另有 firewall include `ssh_boot`（`/data/ssh/ensure_ssh.sh`）兜底。

### 3.2 从 Redir 切到 Tproxy（短窗口 + 自动回退）

```sh
/bin/sh /data/other_vol/ShellCrash/switch_tproxy.sh 45
```

脚本会先备份当前配置、写 `/tmp/tproxy_arm`（deadline=now+45+60），并后台启动 45 秒 deadman
`tproxy_guard.sh waitdeadline 45`，然后改 `redir_mod=Tproxy` 并重启。

**45 秒内**验证通过后执行：

```sh
touch /tmp/tproxy_confirmed
```

未确认或异常时：deadman 到点或 cron 每分钟检查（连续 2 次失败）会自动执行 `force_redir` 回退 Redir。

### 3.3 随时手动回退

```sh
/bin/sh /data/other_vol/ShellCrash/force_redir.sh
```

### 3.4 验收命令

设备侧：

```sh
sh /data/other_vol/ShellCrash/tproxy_guard.sh check        # mode=Tproxy core=<pid> bad=[]
sysctl net.bridge.bridge-nf-call-iptables net.bridge.bridge-nf-call-ip6tables   # 0 / 0
ip rule | grep 1ed4
ip route show table 100
iptables -t mangle -L shellcrash_mark -v -n | grep TPROXY
curl -s -m 4 -o /dev/null -w '%{http_code}\n' -H "Authorization: Bearer <secret>" http://127.0.0.1:9999/version   # 200
```

客户端侧：

```bash
curl -sS -m 6 -o /dev/null -w '%{http_code}\n' --noproxy '*' http://www.gstatic.com/generate_204   # 204
curl -sS -m 6 -o /dev/null -w '%{http_code}\n' --noproxy '*' http://www.baidu.com                   # 200
```

mihomo 连接核对（`<secret>` 见 `/tmp/ShellCrash/config.yaml` 或 `ShellCrash.cfg`）：

```sh
curl -s -H "Authorization: Bearer <secret>" http://127.0.0.1:9999/connections
# 出现 "type":"TProxy","inboundPort":"7893"
```

## 4. 2026-12-19 排查与修复时间线

1. **现象**：切 Tproxy 后客户端断网。dynamic debug 显示 `nf_tproxy_ipv4` listener lookup 命中、
   `xt_TPROXY: redirecting ... -> :7893`（NF_ACCEPT），但客户端收不到有效 SYN-ACK；
   `OutNoRoutes`、`ListenDrops` 随每次 SYN 增长。
2. **误判排除**：
   - 本机有 `/usr/lib/iptables/libxt_TPROXY.so`（不是 issue #1279 缺库问题）；
   - `src_valid_mark=0`、`rp_filter=0`（不是 PR #1399 的问题）；
   - `tcp_fwmark_accept=1`、`ip_nonlocal_bind=1`、`accept_local=1`、`route_localnet=1` 均无效；
   - `-m socket -j DIVERT` 无效：SYN 阶段查不到未完成连接的 socket，已放弃；
   - IPv6 双栈不是根因；临时 `ip addr add 1.1.1.1/32 dev lo` 后 SYN-ACK 恢复正常，反证是
     “源地址=原始目的 IP 的出口路由失败”。
3. **定位**：恢复出厂后启动钩子全丢 → `tproxyfix` 没跑 → bridge-nf 为 `1`。
4. **修复**：两项置 0 后立即通，`ListenDrops`/`OutNoRoutes` 不再增长。
5. **持久化**：恢复 `/data/shellcrash_init.sh`、`/etc/init.d/shellcrash`、S99 软链、`/etc/profile`、
   firewall include；注释 qca-nss-ecm 中设 1 的 4 行；sysctl.d 两项改 0。
6. **切换**：`switch_tproxy.sh 45` → 验收通过 → `touch /tmp/tproxy_confirmed`。
7. **重启实测**：17:49:33 重启 → 17:52 恢复；自动保持 Tproxy，bridge-nf=0，`guard check bad=[]`，
   cron 守卫与 SSH 自启正常，PC 实测 204/200，mihomo 连接为 `TProxy/7893`。

## 5. 恢复出厂 / 固件升级后重建步骤

**先修 sysctl 与启动钩子，再切 Tproxy**：

1. 开启 root / SSH（38402 RPC 或 root 脚本）。
2. 恢复 `/data/other_vol/ShellCrash` 数据目录（若被清空）。
3. 放回 `/data/shellcrash_init.sh`、`/etc/init.d/shellcrash`，执行 `/etc/init.d/shellcrash enable`。
4. `/etc/profile` 末尾加：
   ```sh
   alias crash=" /data/other_vol/ShellCrash/menu.sh"
   export CRASHDIR="/data/other_vol/ShellCrash"
   ```
5. `/etc/config/firewall` 加：
   ```text
   config include 'ShellCrash'
       option type 'script'
       option path '/data/shellcrash_init.sh'
       option enabled '1'
   ```
6. 修复 bridge-nf：
   ```sh
   cp -a /etc/init.d/qca-nss-ecm /etc/init.d/qca-nss-ecm.bak-shellcrash
   sed -i 's/^\([[:space:]]*sysctl -w net\.bridge\.bridge-nf-call-ip.*=1\)/#\1/' /etc/init.d/qca-nss-ecm
   sed -i 's|^\([[:space:]]*echo .net\.bridge\.bridge-nf-call-ip.*=1. >> /etc/sysctl.d/qca-nss-ecm.conf\)|#\1|' /etc/init.d/qca-nss-ecm
   sed -i 's/^net.bridge.bridge-nf-call-ip6tables=1/net.bridge.bridge-nf-call-ip6tables=0/; s/^net.bridge.bridge-nf-call-iptables=1/net.bridge.bridge-nf-call-iptables=0/' /etc/sysctl.d/qca-nss-ecm.conf
   sysctl -w net.bridge.bridge-nf-call-iptables=0
   sysctl -w net.bridge.bridge-nf-call-ip6tables=0
   ```
7. 放回 `switch_tproxy.sh` / `force_redir.sh` / `tproxy_guard.sh`，恢复 crontab 的 `#TPROXY-GUARD` 行，确认 `crond` 运行。
8. 切换并验收（45 秒窗口），确认后 `touch /tmp/tproxy_confirmed`。

## 6. 不要再犯的坑

- 不要把 `net.bridge.bridge-nf-call-iptables` / `ip6tables` 改回 1；`qca-nss-ecm` 每次开机都会试图改回 1。
- 不要用 `-m socket -j DIVERT` 给 Tproxy 分流：SYN 阶段 `xt_socket` 查不到未完成的 socket。
- 不要用 `ip addr add <目标IP>/32 dev lo` 这种 hack 绕过；根因是 bridge-nf。
- 没恢复启动钩子前，不要改 `redir_mod=Tproxy` 并重启。
- 不要把 `1.1.1.1` 超时当作 TPROXY 未通的判据；用 `gstatic 204` / `baidu 200` 与 mihomo `type:TProxy` 验收。
- `/tmp` 重启即清空；`/tmp/tproxy_arm`、`/tmp/tproxy_confirmed` 仅在一次切换窗口内有效。
