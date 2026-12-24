# RD08 ShellCrash 切换 meow 内核教程（保留 mihomo 一键回退）

> 适用设备：Xiaomi BE6500 Pro（RD08，192.168.31.1）· 固件 1.1.123
> 前置：已完成 [07-ShellCrash-Tproxy配置.md](07-ShellCrash-Tproxy配置.md)，ShellCrash 以 `Tproxy` + mihomo 稳定运行
> 结果：ShellCrash 外壳 / 防火墙 / DNS / 守卫 / 面板全部不变，仅把 `CrashCore.raw` 从 mihomo 换成 meow-rs v0.33.3（初始部署为 v0.32.0，2026-12-23 升级 v0.33.1 见 6.7、2026-12-24 升级 v0.33.3 见 6.9；仍以 `CrashCore` 名字运行，`pidof CrashCore`、`killall CrashCore` 天然兼容）
> 配套脚本：本目录 `meow-mode/` 下的 8 个文件（设备上位于 `/data/other_vol/ShellCrash/meow-mode/`）

---

## 一、方案原理

```
客户端 ──► iptables/nft 无关的 ShellCrash iptables TPROXY 规则（不变）
              │  mangle PREROUTING → TPROXY --on-port 7893
              ▼
       meow listeners: tproxy-gw（type: tproxy, listen: '::', port: 7893, transparent: true, firewall: false）
              │  DNS 1053、mixed 7890、API 9999
              ▼
        规则分流 → proxy-providers（type: file，本地清洗后的 provider_*.yaml）
```

meow 与 mihomo 的差异点（已在本机实测并适配）：

| 差异 | mihomo | meow 适配做法 |
| --- | --- | --- |
| Tproxy 监听 | 顶层 `tproxy-port: 7893` 自动监听 | **必须删除**顶层 `tproxy-port` / `redir-port`（否则触发 meow 自带 nftables 主机防火墙，本机无 `nft` 直接断网）；改在配置末尾写 `listeners:`：`type: tproxy, listen: '::', port: 7893, firewall: false, transparent: true, udp: true` |
| 订阅 provider | `type: http` 直拉 | 改为 `type: file` + home 内相对路径 `./provider_<name>.yaml`；由 `update-providers.sh` 用 curl 拉取、清洗后落盘。HTTP provider 直拉会被 `ech-opts` 的 ECH DNS 查询卡住启动（10s+/节点），且 meow hysteria2 解析器拒收 `up: null` / `down: null` |
| provider 的 `proxy:` 字段 | 可写 `proxy: 🟢 直连` | 删除该字段（meow 报 `proxy ... is not a known proxy or group`） |
| DNS `nameserver-policy` 代理标记 | `"https://8.8.8.8/dns-query#🚀 节点选择"` | 改为 `"https://8.8.8.8/dns-query?proxy=🚀 节点选择"`（用 ASCII 模式 `sed -i '/dns-query#/s/#/?proxy=/'` 转换，避免 sed 匹配中文/emoji 失败） |
| 进程名 | `CrashCore` | 以 `CrashCore.raw` 文件名安装，`/tmp/ShellCrash/CrashCore` 软链指向它，`comm=CrashCore` |
| 资源占用 | mihomo 常驻约 57MB 文件 | meow 二进制 15.8MB，运行 RSS 约 48–52MB |
| API | `/version` 返回 `v1.19.35` | `/version` 返回 `{"version":"v0.33.3","meta":true}`（升级前依次为 v0.32.0、v0.33.1）；`/proxies`、`/providers/proxies`、`/rules`、PUT 选组均兼容 Zashboard / ShellCrash `web_save`/`web_restore` |
| 策略组顺序（Zashboard 面板） | 自动创建的 `GLOBAL.all` 保持配置顺序 | meow 自动生成的 `GLOBAL.all` **按名称 Unicode 排序**（主策略组置顶），而 Zashboard 按 `GLOBAL.all` 下标排策略组，面板会变成「漏网之鱼、自动选择、各区域自动…节点选择」的乱序；`clash_modify.sh.meow` 在 `merger_yaml` 里显式补一个 `GLOBAL` 策略组（按 `yamls/config.yaml` 顺序列出 13 个策略组），跳过 meow 自动生成，面板即恢复原顺序 |

---

## 二、目录与文件说明

设备侧 `/data/other_vol/ShellCrash/`：

| 路径 | 作用 |
| --- | --- |
| `CrashCore.raw` | 当前内核（meow，15.1MiB）；与 `meow-mode/meow` 是硬链接（同一 inode，`links=2`），只占一份空间 |
| `meow-mode/meow` | meow 原件（15.1MiB；`switch_meow.sh` 用硬链接装到 `CrashCore.raw`，硬链接失败才回退 `cp`） |
| `meow-mode/CrashCore.mihomo.gz` | gzip -9 压缩备份的 mihomo 原件（19.6MiB，压缩前 54.7MiB，省约 35MiB；解压后 sha256 `482a2c247334e892356598d956d492067d100cc7cc874145b0e0c96e4529db13`，与 PC 本地 `bak20261219` 里原件一致）；`force_mihomo.sh` 用 `gzip -dc` 解压到临时文件后原子替换 `CrashCore.raw` |
| `meow-mode/clash_modify.sh.meow` | 已加入 `.meow_mode` 分支的 `starts/clash_modify.sh`：跳过 `redir-port/tproxy-port`、在 `split_and_customize_yaml_parts` 写入 `listeners`（经 `test_yaml` 用 `meow -t` 预检）、在 `merger_yaml` 转换 `?proxy=`、显式声明 `GLOBAL` 固定面板顺序、清理 meow 不识别/不用的遗留键（`experimental`、顶层 `use-system-hosts`、空 `authentication`）、追加 `connection-notes: true` 与 `sniffer:`（TLS/HTTP/QUIC 嗅探） |
| `meow-mode/tproxy_guard.sh.meow` | 守卫：`check`/`minute` 在 meow 模式下检查 7893/1053 监听；**开机自启失败也能自愈**（meow 模式下无进程/端口/规则缺失连续 2 分钟 → 自动 `force_mihomo.sh --redir`；ShellCrash 正常停止会移除 `shellcrash_mark` 链，此时不干预） |
| `meow-mode/force_redir.sh.meow` | `.meow_mode` 存在时调用 `force_mihomo.sh --redir` |
| `meow-mode/force_mihomo.sh` | **一键回退**：停 ShellCrash → 恢复 mihomo 内核（支持 `CrashCore.mihomo` 或 `CrashCore.mihomo.gz`，先写 `.mihomo.raw.tmp` 再 `mv` 原子替换，避免写穿硬链接）、原 `clash_modify.sh`、原 `yamls/config.yaml`、原守卫、`cache.db` → 删除 `.meow_mode` → 重启 ShellCrash |
| `meow-mode/switch_meow.sh` | **带 120s deadman 的切换脚本**；已识别 `.gz` 备份（不会把 meow 误当 mihomo 备份），安装 meow 内核用硬链接共用 `meow-mode/meow` |
| `meow-mode/deadman.sh` | 窗口内未 `touch /tmp/meow_confirmed` → 自动 `force_mihomo.sh`（恢复到精确的 mihomo+Tproxy 切换前状态） |
| `meow-mode/mk-yamls-file.sh` | 把 `yamls/config.yaml` 的 `proxy-providers` 从 `type: http` 转成 `type: file` + `./provider_<name>.yaml` |
| `meow-mode/update-providers.sh` | 从 `yamls-config-http.orig`（**含订阅链接，仅存设备，勿上传仓库**）提取 URL → curl 拉取 → 剥离 `ech-opts`、清理 `up/down: null` → 写 `provider_<name>.yaml`（chmod 600）→ 可选 API 热刷新 `PUT /providers/proxies/<name>` |
| `meow-mode/yamls-config-http.orig` 等 `*.orig` | 切换前原件备份（`clash_modify.sh.orig`、`tproxy_guard.sh.orig`、`force_redir.sh.orig`、`yamls-config-http.orig`、`cache.db.mihomo.orig`） |
| `configs/.meow_mode` | 模式标记文件（0 字节） |
| `provider_*.yaml` | 清洗后的订阅数据（chmod 600，切勿上传仓库） |
| `rule-providers/` | meow 规则集缓存（首次启动后由跳转/下载生成，保留可缩短启动时间） |

---

## 三、首次部署（从 mihomo+Tproxy 切到 meow）

### 3.1 上传文件

将 `meow-mode/` 下 8 个脚本传到设备 `/data/other_vol/ShellCrash/meow-mode/`（`chmod 700` 目录、`chmod 755` 脚本），并放入 meow 二进制与基线 provider：

```sh
mkdir -p /data/other_vol/ShellCrash/meow-mode
# 上传脚本后：
chmod 755 /data/other_vol/ShellCrash/meow-mode/*.sh /data/other_vol/ShellCrash/meow-mode/*.meow
# meow 原件（当前为 meow-rs v0.33.3 aarch64-musl 发布包，sha256 d996122df68ec80040d7b33353476c44c4916d2be394853b2310fac327147f4f；v0.33.1 为 84087220d6738a057bba57a133e38e435d0ee84c8a548e2eb4eb0b32dabdd6d9；初始 v0.32.0 为 19577abdcef26c4b09bbf4825ddfba5849044b1eb72d2759f6f08a62cf10e773）
cp <meow二进制> /data/other_vol/ShellCrash/meow-mode/meow && chmod 755 /data/other_vol/ShellCrash/meow-mode/meow
# 首份 yamls-config-http.orig 备份（含订阅 URL，留在设备）
cp /data/other_vol/ShellCrash/yamls/config.yaml /data/other_vol/ShellCrash/meow-mode/yamls-config-http.orig
```

> 上机前先在设备上 `sh -n` 检查所有脚本；`meow -t -d /data/other_vol/ShellCrash -f /tmp/predict-config.yaml` 预检预测配置通过（`Configuration test passed`，`rc=0`）再切换。

### 3.2 切换（120 秒 deadman 窗口）

```sh
/bin/sh /data/other_vol/ShellCrash/meow-mode/switch_meow.sh 120
```

脚本按顺序做：备份 `CrashCore.raw → meow-mode/CrashCore.mihomo`（`mv` 同分区不占额外空间）→ 备份原件 → `redir_mod=Tproxy`、`touch configs/.meow_mode` → 准备 provider 文件 → 安装 meow 到 `CrashCore.raw` → 安装 `clash_modify.sh.meow` 并生成 file-provider 版 `yamls/config.yaml` → 安装 meow 版守卫 → **武装秒级 deadman** → `start.sh restart`。

### 3.3 立即验收（窗口内完成，全过再确认）

```sh
p=$(pidof CrashCore)
cat /proc/$p/comm          # CrashCore
netstat -lntp | grep CrashCore   # 0.0.0.0:9999 / 127.0.0.1:7890 / :::7893 / :::1053
/data/other_vol/ShellCrash/tproxy_guard.sh check   # mode=Tproxy core=... bad=[]
curl -s -H "Authorization: Bearer 12345" http://127.0.0.1:9999/version
# {"version":"v0.33.3","meta":true}
ip rule | grep 0x1ed4; iptables -w -t mangle -S shellcrash_mark | grep TPROXY
```

PC 侧（不走代理）：

```bash
curl --noproxy '*' -m 10 -o /dev/null -w '%{http_code}\n' http://www.gstatic.com/generate_204   # 204
curl --noproxy '*' -m 10 -o /dev/null -w '%{http_code}\n' http://www.baidu.com                 # 200
curl --noproxy '*' -m 12 -o /dev/null -w '%{http_code}\n' https://www.google.com/generate_204  # 204
nslookup www.google.com 192.168.31.1   # 返回真实 IP（redir-host，不是 198.18.x.x）
```

全部通过后确认：

```sh
touch /tmp/meow_confirmed
```

> 未确认时 deadman 到点自动 `force_mihomo.sh`，恢复到切换前的 mihomo+Tproxy。

### 3.4 恢复分组选择

meow 不读取 mihomo 的 `cache.db`，首次切换后选择组会回到默认。切换前先用 API 记录 mihomo 各 Selector 的 `now`，切换后用 `PUT /proxies/<group>` 重放（`{"name":"目标"}`，返回 204）。常用偏好：

| 分组 | 选择 |
| --- | --- |
| 🚀 节点选择 | 🇭🇰🇹🇼港台自动 |
| 🤖 AI | 🇺🇸 美国自动 |
| 🎵 TikTok | 🇺🇸 美国自动 |
| 🏞️ Instagram | 🇸🇬 新加坡自动 |
| 🍏 Apple / 🐠 漏网之鱼 / 🪟 Microsoft | DIRECT（对应原 `🟢 直连`） |
| GLOBAL | DIRECT |

> 说明：`🟢 直连`（`type: direct` 自定义代理）在 meow 的 Selector 选项里显示为 `DIRECT`，规则里的 `🟢 直连` 仍正常解析；选完后 meow `store-selected: true` 会自行持久化，重启后保持（实测通过 `web_restore` + meow 自身缓存恢复）。

---

## 四、一键回退 / 应急

```sh
/bin/sh /data/other_vol/ShellCrash/meow-mode/force_mihomo.sh
```

- 不带参数：恢复 mihomo + **Tproxy**（切换前的精确状态）
- 带 `--redir`：恢复 mihomo + **Redir**（守卫/死信兜底用）
- 恢复内容：`CrashCore.raw`、`starts/clash_modify.sh`、`yamls/config.yaml`、`tproxy_guard.sh`、`force_redir.sh`、`cache.db`，删除 `.meow_mode` 与临时标记，重启 `ShellCrash`

其他入口：

- `/bin/sh /data/other_vol/ShellCrash/force_redir.sh`：meow 模式下直接走 `force_mihomo.sh --redir`
- 定时守卫 `tproxy_guard.sh minute`（每分钟，crontab `#TPROXY-GUARD`）：meow 模式下 7893/1053/规则/进程异常连续 2 次 → `force_mihomo.sh --redir`；开机若 meow 启动失败也能在 2 分钟内自动换成 mihomo 自愈

---

## 五、重启测试结果（2026-12-20 实测）

`reboot` 后约 40–50 秒 SSH 恢复，开机自启链路自动生效：

- `pidof CrashCore` = meow 进程，`comm=CrashCore`，cmdline `/tmp/ShellCrash/CrashCore -d /data/other_vol/ShellCrash -f /tmp/ShellCrash/config.yaml`
- 监听：`0.0.0.0:9999`、`127.0.0.1:7890`、`:::7893`、`:::1053`
- `/version` 返回 `v0.32.0; meta:true`；`providers`：Airport_01=55、Airport_02=110、Airport_03=49、mitce=2（当时 4 个机场；第 4 个 mitce 已于 2026-12-23 移除，见 6.6）
- `tproxy_guard.sh check`：`mode=Tproxy core=... bad=[]`；`bridge-nf-call-iptables/ip6tables` 仍为 `0 0`
- PC：baidu 200 / gstatic 204 / google 204 / github 200 / youtube 200（含 IPv6 直连与代理），DNS 返回真实 IP
- 分组选择保持：🚀 节点选择=🇭🇰🇹🇼港台自动、🤖 AI=🇺🇸 美国自动、TikTok/Instagram/DIRECT 各就各位
- 内存：meow RSS ≈ 48–52MB；`/data/other_vol` 剩余约 78MB（已清理临时 `meow-test/`）
- **2026-12-20 17:09 空间优化后复测**：`CrashCore.mihomo` 54.7MiB 改为 `CrashCore.mihomo.gz` 19.6MiB（`gzip -9`，解压 sha256 一致），`CrashCore.raw` 与 `meow-mode/meow` 改硬链接（同 inode `links=2`）；`/data/other_vol/ShellCrash` 从 96.6MiB 降到 46.3MiB，`/data/other_vol` 可用从 78.2MiB 升到约 103.5MiB。`start.sh restart` 后 `pid=CrashCore`、`/version` v0.32.0、`bad=[]`、4 个 provider 正常（当时含 mitce）、GLOBAL 顺序保持、分组选择未丢，PC baidu 200 / gstatic 204 / google 204 / github 200，meow RSS 40–53MB

---

## 六、meow 特性与配置体检（2026-12-20）

本节体检基于当时运行的 meow-rs **v0.32.0**（2026-12-17 发布）；2026-12-23 升级到 **v0.33.1**，2026-12-24 升级到最新稳定版 **v0.33.3**（2026-12-23 发布），升级记录见 6.7、6.9。用 `meow -t`、`GET /configs`、`GET /dns/query`、`GET /connections`、`GET /logbook` 逐项对照后，做了以下清理与启用：

### 6.1 清理的无效/遗留配置（已在设备生效）

| 项 | 位置 | 问题 | 处理 |
| --- | --- | --- | --- |
| `experimental: {ignore-resolve-fail: true, interface-name: en0}` | ShellCrash `set.yaml` 固定生成 | meow 不识别整个 `experimental` 块；`en0` 是 macOS 遗留，每次都刷 unknown keys 告警 | `clash_modify.sh.meow` 在 meow 模式下删除顶层行（meow 原生 `interface-name` 是顶层键，路由器不需要设） |
| 顶层 `use-system-hosts: true` | ShellCrash `hosts.yaml` 固定生成 | meow 要求 `use-system-hosts` 放在 `dns:` 内，顶层写法被忽略 | 从 `yamls/user.yaml` 的 `dns:` 里启用 `use-system-hosts: true`，并删除生成配置里的顶层行；实测 `/dns/query?name=localhost` 返回 `127.0.0.1` |
| `dns.ipv6: true`、`dns.cache-algorithm: arc` | `yamls/user.yaml` | meow DNS 不识别这两个 mihomo 键（IPv6 开关在顶层 `ipv6: true`） | 从 `user.yaml` 删除；实测 `www.google.com` 仍返回 AAAA |
| 空 `authentication: [""]` | ShellCrash `set.yaml` 用空变量生成 | meow 把它当空认证列表，属无效行 | 生成配置中删除（若以后在 ShellCrash 设置了认证，该行非空则保留） |
| `fakeipfilter_cn` / `fakeipfilter_!cn` 规则集 | `yamls/config.yaml`、`yamls-config-http.orig` | fake-ip 已关，两个规则集从未被引用，仍每天 HTTP 拉取一次 | 从两份配置删除，并删 `rule-providers/fakeipfilter_*.yaml` 缓存；规则集缓存从 25 个降到 23 个 |

清理后 `meow -t` 校验的顶层/DNS/嗅探告警为 **0**。

### 6.2 启用的 meow 扩展

- **`sniffer:`（TLS/HTTP/QUIC 域名嗅探）**：`enable: true, timeout: 100, parse-pure-ip: true, override-destination: false, skip-domain: ['+.push.apple.com']`，端口 `TLS: [443, 8443]`、`HTTP: [80, 8080-8880]`、`QUIC: [443]`。
  - 作用：客户端走 DoH 或使用缓存 IP、DNS 反查表里没有域名时，仍能嗅出 SNI/Host 命中域名规则；不修改目标地址（`override-destination: false`）。
  - 实测：PC 上 `curl --resolve www.youtube.com:443:142.251.154.4 https://www.youtube.com/`（完全不经过路由器 DNS），`/connections` 中该连接 `host: ""`、`sniffHost: "www.youtube.com"`、`rulePayload: "youtube_domain"`、`chains: ["🇭🇰香港HY2-001|家宽", "🇭🇰🇹🇼港台自动", "🚀 节点选择"]`，分流正确。
- **`connection-notes: true`**：meow 扩展，设计上用于 `GET /connections/{id}` 记录 DNS/规则匹配/拨号链路。配置已写入并生效；实测 v0.32.0 经 TPROXY 的连接 `notes` 仍返回空数组（API 兼容、无副作用，留待后续版本观察）。
- **`logbook`（默认开启）**：`GET /logbook?level=warning&limit=20` 查看重启、重载、provider/规则更新等引擎事件；实测 `engine.start`/`engine.stop`/`config.reload` 记录正常，`level=warning` 为空。
- **`traffic-ledger`（默认开启）**：`/data/other_vol/ShellCrash/traffic/traffic.db`，`GET /traffic/ledger` 可按天、主机、策略、接口查询流量。
- 其它兼容可用的 API：`/statistics`、`/dns/results`、`/cache/dns/flush`、`/providers/rules`、`/listeners`、`/metrics`。

### 6.3 已知无害告警（不用处理）

- `unknown keys in proxy ...: alterId, cipher`：Airport_02 的 94 个 vless 节点带这两个 mihomo 遗留字段，meow 忽略；不要全局删 `cipher`，否则会误伤 ss 节点。
- `hysteria2[...]: skip-cert-verify is ignored because fingerprint is set`：节点自带证书指纹时以指纹为准，更安全。
- `flow: xtls-rprx-vision applies to TCP only`：说明类提示；本机已用规则拒绝非 CN 的 UDP 443（QUIC），客户端会回退 TCP。

### 6.4 暂不启用的功能

- `tun`：路由器继续用 ShellCrash iptables TPROXY，不需要 TUN。
- `enhanced-mode: fake-ip`：保持 `redir-host`，避免与 dnsmasq 现有链路变化。
- `dialer-proxy` 链式代理、MASQUE、WireGuard 等：当前订阅用不到。
- provider `health-check.lazy`：v0.32.0 未实现；**v0.33.0 起已实现**（空闲 provider 跳过周期探测，启动与成员变更时仍全量扫一次）。当前配置未启用，需要省 CPU 时可在 `proxy-providers.<name>` 下加 `lazy: true` 后重启验证。
- `prefer-h3`：需要构建带 `dns-quic` 特性，当前 release 未确认，不盲开。

### 6.5 部署与验收（2026-12-20 17:19 实测）

- 原件备份在设备 `meow-mode/backup-20261220/`（`user.yaml`、`yamls-config.yaml`、`yamls-config-http.orig`、`clash_modify.sh`）。
- `start.sh restart` 后：`pid comm=CrashCore`、`/version` v0.32.0、`tproxy_guard.sh check` `bad=[]`、4 个 provider（55/110/49/2；2026-12-23 移除 mitce 后为 3 个）、23 个 rule-providers；`/configs` 显示 `sniffing: true`、`redir-port: 0`、`tproxy-port: 0`。
- PC：baidu 200 / gstatic 204 / google 204 / github 200；DNS `www.google.com` 返回真实 IPv4/IPv6；meow RSS ≈ 49MB；`/data/other_vol` 可用约 103MB。

### 6.6 移除第 4 个机场 mitce（2026-12-23）

第 4 个机场（`mitce`，订阅来自 `sub.mitce.io`）不再使用，已从设备与本地配置副本中完整移除，只保留 `Airport_01`、`Airport_02`、`Airport_03` 三个机场。

设备端改动（`/data/other_vol/ShellCrash/`）：

| 文件 | 改动 |
| --- | --- |
| `meow-mode/yamls-config-http.orig` | 删除 `mitce` 的 `proxy-providers` 整段（含订阅 URL），保留 `Airport_01/02/03` |
| `meow-mode/update-providers.sh` | 刷新循环改为 `for n in Airport_01 Airport_02 Airport_03`，注释同步由 4 个改 3 个 |
| `yamls/config.yaml` | 用 `meow-mode/mk-yamls-file.sh` 由前者重新生成，`proxy-providers` 只剩 3 个 `type: file` |
| `provider_mitce.yaml` | 删除（旧节点缓存） |
| `meow-mode/backup-20261223-drop-mitce/` | 改动前备份：`yamls-config.yaml`、`yamls-config-http.orig`、`update-providers.sh`、`provider_mitce.yaml` |

验收（`start.sh restart` 后实测，服务日志 `2026-12-23_11:36:52~ShellCrash服务已启动！`）：

- `/version` 返回 `v0.32.0; meta:true`；`/providers/proxies` 仅 `Airport_01=54`、`Airport_02=109`、`Airport_03=48`，无 mitce 节点残留
- `tproxy_guard.sh check`：`mode=Tproxy core=... bad=[]`；`tproxy_guard.sh minute` rc=0，未产生 `/tmp/tproxy_guard_fails`
- 监听 `:::7893`、`:::1053`、`127.0.0.1:7890`、`0.0.0.0:9999` 正常；`start.sh restart` 后约数秒端口才就绪，属正常启动过程
- PC：baidu 200 / gstatic 204 / google 204；策略组加载正常，🚀 节点选择=🇭🇰🇹🇼港台自动 未丢
- 守卫与一键回退脚本（`force_mihomo.sh` 等）未改动，仍可用

回滚（恢复 mitce）：把备份目录里的 4 个文件覆盖回原位置，执行 `/bin/sh /data/other_vol/ShellCrash/meow-mode/mk-yamls-file.sh`，再 `start.sh restart`。

### 6.7 升级 meow 内核到 v0.33.1（2026-12-23）

上游仓库 `meow-rs/meow-rs` 发布稳定版 **v0.33.1**（2026-12-21，前序 v0.33.0 同日发布；v0.32.0 为 2026-12-17），已从 v0.32.0 升级。

发布包与校验（本机留存 `D:/节点工具/meow-rs/v0.33.1/`）：

- `meow-v0.33.1-aarch64-unknown-linux-musl.tar.gz`（9404702 bytes）sha256 `19cd19555b55575d15974548ba60c84ee64b80e04917c9cc7f7d929fdce7deaf`
- 包内 `meow` 二进制（15926888 bytes，ELF 64-bit ARM aarch64 静态链接）sha256 `84087220d6738a057bba57a133e38e435d0ee84c8a548e2eb4eb0b32dabdd6d9`
- `meow.new -v` → `Meow Meta 0.33.1`

升级步骤（带 deadman，失败自动回退 mihomo）：

1. 上传 `/data/other_vol/ShellCrash/meow-mode/meow.new`，`chmod 755`，设备上核对 sha256。
2. 预检：`meow.new -v`；`meow.new -t -d /data/other_vol/ShellCrash -f /tmp/ShellCrash/config.yaml` 返回 `Configuration test passed`、`rc=0`（当前配置 256 行告警输出均为已知无害项：103 条 `unknown keys in proxy`（含 `alterId`/`cipher`/`mport`）、30 条 `skip-cert-verify is ignored`、若干 `xtls-rprx-vision` 说明）。
3. 备份旧内核：`meow-mode/backup-v0.32.0/meow.v0.32.0.gz`（`gzip -9`，约 8.1MiB）+ `meow.v0.32.0.sha256`。
4. 武装 `deadman.sh 120`（`/tmp/meow_switch_arm` + 清 `/tmp/meow_confirmed`）→ `start.sh stop` → `ln -f meow.new meow` → 删 `CrashCore.raw` 后 `ln meow CrashCore.raw`（保持硬链接 `links=2`）→ `start.sh start`。
5. 端口就绪后按 3.3 验收，通过立即 `touch /tmp/meow_confirmed` 并删 `/tmp/meow_switch_arm` 解除 deadman；删除 `meow.new`。

验收（`start.sh` 日志 `2026-12-23_11:45:34~ShellCrash服务已启动！`）：

- `/version` 返回 `v0.33.1; meta:true`；`pid=1343 comm=CrashCore`，`/proc/1343/exe → CrashCore.raw`，`meow` 与 `CrashCore.raw` 同 inode（`links=2`）
- providers：`Airport_01=54`、`Airport_02=109`、`Airport_03=48`；rule-providers 23 个全部加载
- 策略组保持：`🚀 节点选择=🇭🇰🇹🇼港台自动`（46 节点）、`🤖 AI=🇺🇸 美国自动`、`GLOBAL=🚀 节点选择`
- `tproxy_guard.sh check` → `mode=Tproxy core=1343 bad=[]`；`minute` rc=0；监听 `:::7893`、`:::1053`、`127.0.0.1:7890`、`0.0.0.0:9999`
- PC：baidu 200 / gstatic 204 / google 204 / github 200；meow RSS ≈ 50MB；`/data/other_vol` 可用约 91MB（含旧内核 8.1MiB 备份）
- `logbook` 仍为 enabled（`external-controller` 已配置，v0.33.1 的 headless 默认关闭规则不触发）；`/traffic/ledger` 返回 200
- `logbook` 出现 `rule-provider.update` 报错（`testingcf.jsdelivr.net` TLS 15s 超时），全部走本地 `rule-providers/` 缓存，不影响分流与联网；真实原因是路由器直连 Cloudflare 镜像不稳定，已于当日 6.8 切换到 `fastly.jsdelivr.net` 修复

v0.33.x 与本机相关的变更：

- `health-check.lazy: true` 现在真正生效（空闲 provider 跳过周期探测），可按需启用
- `logbook` / `traffic-ledger` 在无 `external-controller` 的 headless 模式默认关闭；本机有 API 端口，行为不变
- 新增 `POST /upgrade/ui` 面板在线升级、AnyTLS 会话池参数、WireGuard 节点内 DNS、TUN 连接复用修复、非回环未认证 API 拒绝等（本机不涉及 TUN/WireGuard/服务端入站）
- 新内核二进制比 v0.32.0 大 45KB（15926888 vs 15881704 bytes），RSS 仍在 50MB 左右

回滚到 v0.32.0：

```sh
CR=/data/other_vol/ShellCrash; M=$CR/meow-mode
/bin/ash $CR/start.sh stop
gzip -dc $M/backup-v0.32.0/meow.v0.32.0.gz > $M/meow && chmod 755 $M/meow
rm -f $CR/CrashCore.raw && ln $M/meow $CR/CrashCore.raw
/bin/ash $CR/start.sh start
# 校验：/version 应回到 v0.32.0，tproxy_guard.sh check 输出 bad=[]
```

紧急兜底仍是一键回退 mihomo：`/bin/sh /data/other_vol/ShellCrash/meow-mode/force_mihomo.sh`。

### 6.8 修复 rule-provider 刷新超时：镜像切换 testingcf → fastly（2026-12-23）

**现象**：`logbook` 反复出现 `rule-provider.update` 警告，例如 `Updating rule provider 'tiktok_domain' failed: TLS handshake to testingcf.jsdelivr.net timed out after 15s`（面板提示 `rule-provider refresh failed`）。每天 24h 定时刷新和重启后的刷新都会有一部分规则集超时，个别报 `dial via proxy 'DIRECT': IO error: TCP candidate timed out`。

**原因定位**（路由器上实测）：

| 检查项 | 结果 |
| --- | --- |
| meow 拉取规则集走哪条链路 | rule-provider 未配置 `proxy:` 时默认 **DIRECT**（`effective_download_proxy`），不经代理 |
| `testingcf.jsdelivr.net` 直连 IPv4 | 6 次中 2 次 8s 超时，其余约 1.0s；不稳定 |
| `testingcf.jsdelivr.net` 直连 IPv6 | 3/3 全部超时（到 Cloudflare 的 IPv6 路径基本不可用） |
| `fastly.jsdelivr.net` 直连 | IPv6 7/7 约 0.38s；IPv4 4/4 约 0.93s；`.mrs` 文件 200（1385 bytes） |
| `cdn.jsdelivr.net` | 全部 0.5–7.5s 连接失败，不可用 |
| `gcore.jsdelivr.net` | 6 次中 1 次超时，且多次 4.9s，偏慢 |
| 缓存是否受损 | 无：失败的规则集继续用 `rule-providers/` 本地缓存，实际分流正常 |

**改动**（设备端，先备份到 `meow-mode/backup-20261223-fastly-cdn/`：`yamls-config.yaml`、`yamls-config-http.orig`、`running-config.yaml`）：

1. `meow-mode/yamls-config-http.orig` 与 `yamls/config.yaml` 中 23 处 `https://testingcf.jsdelivr.net/` 全部替换为 `https://fastly.jsdelivr.net/`（`sed -i 's#https://testingcf\.jsdelivr\.net/#https://fastly.jsdelivr.net/#g'`）。
2. `CrashCore.raw -t -d /data/other_vol/ShellCrash -f yamls/config.yaml` 预检 `rc=0`、无 `error`。
3. 运行配置 `/tmp/ShellCrash/config.yaml` 同样替换，拷为 `/data/other_vol/ShellCrash/.run-config.yaml`，`PUT /configs?force=true`（`{"path":"/data/other_vol/ShellCrash/.run-config.yaml"}`）返回 204 热加载，随后删除临时文件；**未重启内核**（`pid=1343` 不变）。

**验收**：

- `PUT /providers/rules/<name>` 逐个刷新 23 个规则集：23/23 返回 204，耗时 0.36–2.87s，`logbook` 新增 warning 数为 0，`/providers/rules` 的 `updatedAt` 全部更新到 2026-12-23T03:52Z，缓存文件 mtime 同步刷新
- 联网：PC baidu 200 / gstatic 204 / google 204 / github 200
- 守卫：`tproxy_guard.sh check` → `bad=[]`、`minute` rc=0；`/data/other_vol` 可用约 92MB

**说明**：meow 的 rule-provider 支持 mihomo 兼容的 `proxy:` 字段（留空 = DIRECT）；如果以后某个镜像直连又抖动，可在对应 provider 后加 `proxy: 🚀 节点选择` 走代理拉取。回滚：把备份目录里的 `yamls-config.yaml`、`yamls-config-http.orig` 覆盖回原位，执行 `PUT /configs` 热加载或 `start.sh restart`。

### 6.9 升级 meow 内核到 v0.33.3（2026-12-24）

上游 `meow-rs/meow-rs` 发布稳定版 **v0.33.3**（2026-12-23 12:41 UTC）。其中 `v0.33.2` 的 GitHub Release 制品因 Alpine CDN 轮换 `apk-tools-static` 导致打包被跳过，v0.33.3 补发了完整的 0.33.2 引擎与安全更新及打包修复；对本机最有价值的是 `maxminddb` 升级到 `0.31.0`（`RUSTSEC-2026-0712` / `GHSA-hj94-g986-h9r7`，GeoIP/ASN `.mmdb` 解析防资源耗尽），以及 WireGuard 休眠/DDNS 恢复、AnyTLS 晚到 `SYNACK` 日志降级、健康检查失效成员日志去重、TProxy/HTTP/UDP 拨号错误补充出站上下文。无破坏性配置变更。

发布包与校验（本机留存 `D:/节点工具/meow-rs/v0.33.3/`）：

- `meow-v0.33.3-aarch64-unknown-linux-musl.tar.gz`（9417077 bytes）sha256 `fdc68a0804c4d40528629b36087791bcb797a2d773318a1354d76f1035bf1a70`
- 包内 `meow` 二进制（15946472 bytes，ELF 64-bit ARM aarch64 静态链接）sha256 `d996122df68ec80040d7b33353476c44c4916d2be394853b2310fac327147f4f`
- `meow.new -v` → `Meow Meta 0.33.3`

升级步骤（与 6.7 一致，全程带 deadman 自动回退）：

1. 上传 `meow.new` 到 `meow-mode/`，核对 sha256，预检 `meow.new -v` 与 `meow.new -t -d /data/other_vol/ShellCrash -f /tmp/ShellCrash/config.yaml` → `Configuration test passed`、`rc=0`（256 行已知无害告警：103 条 `unknown keys in proxy`、30 条 `skip-cert-verify is ignored`）。
2. 旧内核备份：`meow-mode/backup-v0.33.1/meow.v0.33.1.gz`（`gzip -9`，8502036 bytes）+ `meow.v0.33.1.sha256`。
3. 武装 `deadman.sh 120` → `start.sh stop` → `ln -f meow.new meow`、重建 `CrashCore.raw` 硬链接 → `start.sh start`（`2026-12-24_08:21:29~ShellCrash服务已启动！`）。
4. 验收通过后 `touch /tmp/meow_confirmed` 并删 `/tmp/meow_switch_arm` 解除 deadman，删除 `meow.new` 与确认标记。

验收：

- `/version` → `v0.33.3; meta:true`；`pid=18862 comm=CrashCore`，`/proc/18862/exe → CrashCore.raw`，`meow` 与 `CrashCore.raw` 同 inode（`links=2`，15946472 bytes）
- providers：`Airport_01=54`、`Airport_02=109`、`Airport_03=48`；rule-providers 23 个全部加载；策略组选择保持：`🚀 节点选择=🇭🇰🇹🇼港台自动`、`🤖 AI=🇺🇸 美国自动`、`GLOBAL=🚀 节点选择`
- `tproxy_guard.sh check` → `mode=Tproxy core=18862 bad=[]`；`minute` rc=0；监听 `:::7893`、`:::1053`、`127.0.0.1:7890`、`0.0.0.0:9999`
- 联网：PC baidu 200 / gstatic 204 / google 204 / github 200；`nslookup www.google.com 192.168.31.1` 返回真实 IPv4/IPv6
- `logbook` 升级后新增 warning 为 0（fastly 镜像生效后的规则集刷新无超时）；meow RSS ≈ 45MB；`/data/other_vol` 可用约 85MB（含 v0.33.1 备份）

回滚到 v0.33.1：

```sh
CR=/data/other_vol/ShellCrash; M=$CR/meow-mode
/bin/ash $CR/start.sh stop
gzip -dc $M/backup-v0.33.1/meow.v0.33.1.gz > $M/meow && chmod 755 $M/meow
rm -f $CR/CrashCore.raw && ln $M/meow $CR/CrashCore.raw
/bin/ash $CR/start.sh start
# 校验：/version 应回到 v0.33.1，tproxy_guard.sh check 输出 bad=[]
```

紧急兜底仍是一键回退 mihomo：`/bin/sh /data/other_vol/ShellCrash/meow-mode/force_mihomo.sh`。

---

## 七、常见问题

**Q1：为什么不能直接用 meow 的 `tproxy-port`？**
meow 顶层 `tproxy-port` 会启用它自带的 nftables 主机防火墙（本机 OpenWrt 18.06 没有 `nft` 命令），同时默认是 REDIRECT 语义；所以必须删掉顶层端口，改用 `listeners: type: tproxy + transparent: true + firewall: false`，由 ShellCrash 的 iptables TPROXY 规则接管。

**Q2：订阅为什么必须清洗？**
meow 对 `ech-opts` 会先做 ECH HTTPS DNS 查询，网络异常时每个节点阻塞 10 秒以上拖慢启动甚至起不来；hysteria2 节点里的 `up: null` / `down: null` 会被解析器直接拒绝。`update-providers.sh` 用 ASCII 规则剥离这两类字段后再写 `provider_*.yaml`。

**Q3：`update-providers.sh` 怎么更新订阅？**
在设备上跑 `/bin/sh /data/other_vol/ShellCrash/meow-mode/update-providers.sh`（默认会顺带 `PUT /providers/proxies/<name>` 热刷新；加 `--no-api` 只更新文件）。订阅 URL 来自 `meow-mode/yamls-config-http.orig`，**此文件包含订阅 token，仅留设备，不入库、不外传**。换机场时只改该文件里的 `url:`，再跑一次 `update-providers.sh` + `start.sh restart`。

**Q4：监控端口和健康判据有什么变化？**
mihomo 模式守卫用 API `/version` 200 判断；meow 模式改为 `netstat` 检查 `:7893` 与 `:1053` 监听（API 端口 9999 若绑定失败不影响转发，仍可用 `curl /version` 人工确认）。面板地址仍是 `http://192.168.31.1:9999/ui`。

**Q5：怎么彻底回到纯 mihomo 并删除 meow？**
先 `force_mihomo.sh` 回退并确认 mihomo 正常，再删除 `/data/other_vol/ShellCrash/meow-mode/`、`provider_*.yaml`、`configs/.meow_mode`；`rule-providers/` 可留可删。

**Q6：升级 meow 怎么做？**
按 6.7 / 6.9 流程：上传新二进制为 `meow.new` → 核对 sha256、`meow.new -v`、`meow.new -t -f /tmp/ShellCrash/config.yaml` 预检通过 → 旧内核 `gzip -9` 备份到 `meow-mode/backup-v<旧版本>/` → 武装 `deadman.sh 120` → `start.sh stop` → `ln -f meow.new meow` 并重建 `CrashCore.raw` 硬链接 → `start.sh start` → 120 秒内按 3.3 验收，通过后 `touch /tmp/meow_confirmed` 解除 deadman；失败自动回退 mihomo，旧内核可用备份还原。

**Q7：面板策略组顺序乱了、少了个「韩国自动」？**
- 顺序乱是 meow 自动生成的 `GLOBAL` 按名称 Unicode 排序（Zashboard 按 `GLOBAL.all` 下标渲染策略组）导致的，已在 `clash_modify.sh.meow` 的 `merger_yaml` 中显式声明 `GLOBAL`：`proxies: [🚀 节点选择, ♻️ 自动选择, 🇭🇰🇹🇼港台自动, 🇯🇵 日本自动, 🇰🇷 韩国自动, 🇸🇬 新加坡自动, 🇺🇸 美国自动, 🤖 AI, 🏞️ Instagram, 🎵 TikTok, 🪟 Microsoft, 🍏 Apple, 🐠 漏网之鱼]`，面板顺序即与 `yamls/config.yaml` 一致；增删策略组时同步改这一行。
- 不需要重启也可热生效：把带 `GLOBAL` 行的配置传到 `/data/other_vol/ShellCrash/.run-config.yaml`，`curl -X PUT 'http://127.0.0.1:9999/configs?force=true' -H 'Authorization: Bearer 12345' -H 'Content-Type: application/json' -d '{"path":"/data/other_vol/ShellCrash/.run-config.yaml"}'`（返回 204，旧连接会断开但配置立即生效，测完删除该文件）。
- 「韩国自动」是空组（`all: []`，3 个机场当前都没有命中过滤的韩国节点），Zashboard 自动隐藏空组，所以面板显示 12 个策略组而非 13 个，属正常现象；不想要可在 `yamls/config.yaml` 删掉该组并从 `GLOBAL` 列表移除。
