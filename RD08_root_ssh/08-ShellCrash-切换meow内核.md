# RD08 ShellCrash 切换 meow 内核教程（保留 mihomo 一键回退）

> 适用设备：Xiaomi BE6500 Pro（RD08，192.168.31.1）· 固件 1.1.123
> 前置：已完成 [07-ShellCrash-Tproxy配置.md](07-ShellCrash-Tproxy配置.md)，ShellCrash 以 `Tproxy` + mihomo 稳定运行
> 结果：ShellCrash 外壳 / 防火墙 / DNS / 守卫 / 面板全部不变，仅把 `CrashCore.raw` 换成 meow-rs；仍以 `CrashCore` 名字运行，`pidof CrashCore`、`killall CrashCore` 天然兼容
> 配套脚本：本目录 `meow-mode/` 下的 8 个脚本（设备上位于 `/data/other_vol/ShellCrash/meow-mode/`）

---

## 一、方案原理

```
客户端 ──► ShellCrash iptables TPROXY 规则（不变）
              │  mangle PREROUTING → TPROXY --on-port 7893
              ▼
       meow listeners: tproxy-gw（type: tproxy, listen: '::', port: 7893, transparent: true, firewall: false）
              │  DNS 1053、mixed 7890、API 9999
              ▼
        规则分流 → proxy-providers（type: file，本地清洗后的 provider_*.yaml）
```

meow 与 mihomo 的差异及适配做法：

| 差异 | mihomo | meow 适配做法 |
| --- | --- | --- |
| Tproxy 监听 | 顶层 `tproxy-port: 7893` 自动监听 | **必须删除**顶层 `tproxy-port` / `redir-port`（否则触发 meow 自带 nftables 主机防火墙，本机无 `nft` 直接断网）；改在配置末尾写 `listeners:`：`type: tproxy, listen: '::', port: 7893, firewall: false, transparent: true, udp: true` |
| 订阅 provider | `type: http` 直拉 | 改为 `type: file` + home 内相对路径 `./provider_<name>.yaml`；由 `update-providers.sh` 用 curl 拉取、清洗后落盘。HTTP provider 直拉会被 `ech-opts` 的 ECH DNS 查询卡住启动（10s+/节点），且 meow hysteria2 解析器拒收 `up: null` / `down: null` |
| provider 的 `proxy:` 字段 | 可写 `proxy: 🟢 直连` | 删除该字段（meow 报 `proxy ... is not a known proxy or group`） |
| DNS `nameserver-policy` 代理标记 | `"https://8.8.8.8/dns-query#🚀 节点选择"` | 改为 `"https://8.8.8.8/dns-query?proxy=🚀 节点选择"`（用 ASCII 模式 `sed -i '/dns-query#/s/#/?proxy=/'` 转换，避免 sed 匹配中文/emoji 失败） |
| 进程名 | `CrashCore` | 以 `CrashCore.raw` 文件名安装，`/tmp/ShellCrash/CrashCore` 软链指向它，`comm=CrashCore` |
| API | `/version` 返回 `v1.19.35` | `/version` 返回 `{"version":"<meow版本>","meta":true}`；`/proxies`、`/providers/proxies`、`/rules`、PUT 选组均兼容 Zashboard / ShellCrash `web_save`/`web_restore` |
| 策略组顺序（Zashboard 面板） | 自动创建的 `GLOBAL.all` 保持配置顺序 | meow 自动生成的 `GLOBAL.all` **按名称 Unicode 排序**（主策略组置顶），而 Zashboard 按 `GLOBAL.all` 下标排策略组，面板会变成乱序；`clash_modify.sh.meow` 在 `merger_yaml` 里显式补一个 `GLOBAL` 策略组（按 `yamls/config.yaml` 顺序列出 13 个策略组），跳过 meow 自动生成，面板即恢复原顺序 |

---

## 二、目录与文件说明

设备侧 `/data/other_vol/ShellCrash/`：

| 路径 | 作用 |
| --- | --- |
| `CrashCore.raw` | 当前内核（meow）；与 `meow-mode/meow` 硬链接（同一 inode，`links=2`），只占一份空间 |
| `meow-mode/meow` | meow 原件；`switch_meow.sh` 用硬链接装到 `CrashCore.raw`，硬链接失败才回退 `cp` |
| `meow-mode/CrashCore.mihomo.gz` | `gzip -9` 压缩备份的 mihomo 原件；`force_mihomo.sh` 用 `gzip -dc` 解压到 `.mihomo.raw.tmp` 后原子替换 `CrashCore.raw`（避免写穿硬链接） |
| `meow-mode/clash_modify.sh.meow` | 已加入 `.meow_mode` 分支的 `starts/clash_modify.sh`：跳过 `redir-port/tproxy-port`、在 `split_and_customize_yaml_parts` 写入 `listeners`（经 `test_yaml` 用 `meow -t` 预检）、在 `merger_yaml` 转换 `?proxy=`、显式声明 `GLOBAL` 固定面板顺序、清理 meow 不识别的遗留键、追加 `connection-notes: true` 与 `sniffer:` |
| `meow-mode/tproxy_guard.sh.meow` | 守卫：`check`/`minute` 在 meow 模式下检查 7893/1053 监听；**开机自启失败也能自愈**（meow 模式下无进程/端口/规则缺失连续 2 分钟 → 自动 `force_mihomo.sh --redir`；ShellCrash 正常停止会移除 `shellcrash_mark` 链，此时不干预） |
| `meow-mode/force_redir.sh.meow` | `.meow_mode` 存在时调用 `force_mihomo.sh --redir` |
| `meow-mode/force_mihomo.sh` | **一键回退**：停 ShellCrash → 恢复 mihomo 内核（支持 `CrashCore.mihomo` 或 `CrashCore.mihomo.gz`，先写临时文件再 `mv` 原子替换）、原 `clash_modify.sh`、原 `yamls/config.yaml`、原守卫、`cache.db` → 删除 `.meow_mode` → 重启 ShellCrash |
| `meow-mode/switch_meow.sh` | **带 deadman 的切换脚本**；识别 `.gz` 备份，安装 meow 内核用硬链接共用 `meow-mode/meow` |
| `meow-mode/deadman.sh` | 窗口内未 `touch /tmp/meow_confirmed` → 自动 `force_mihomo.sh`（恢复到精确的 mihomo+Tproxy 切换前状态） |
| `meow-mode/mk-yamls-file.sh` | 把 `yamls-config-http.orig` 的 `proxy-providers` 从 `type: http` 转成 `type: file` + `./provider_<name>.yaml`，生成 `yamls/config.yaml` |
| `meow-mode/update-providers.sh` | 从 `yamls-config-http.orig`（**含订阅链接，仅存设备，勿上传仓库**）提取 URL → curl 拉取 → 剥离 `ech-opts`、清理 `up/down: null` → 写 `provider_<name>.yaml`（chmod 600）→ 可选 API 热刷新 `PUT /providers/proxies/<name>` |
| `meow-mode/*.orig` | 切换前原件备份（`clash_modify.sh.orig`、`tproxy_guard.sh.orig`、`force_redir.sh.orig`、`yamls-config-http.orig`、`cache.db.mihomo.orig`） |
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
# meow 原件（当前使用 meow-rs v0.33.3 aarch64-musl 发布包，二进制 sha256 d996122df68ec80040d7b33353476c44c4916d2be394853b2310fac327147f4f）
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

> 说明：`🟢 直连`（`type: direct` 自定义代理）在 meow 的 Selector 选项里显示为 `DIRECT`，规则里的 `🟢 直连` 仍正常解析；选完后 meow `store-selected: true` 会自行持久化，重启后保持。

---

## 四、日常使用与维护

### 4.1 更新订阅

```sh
/bin/sh /data/other_vol/ShellCrash/meow-mode/update-providers.sh
```

默认会顺带 `PUT /providers/proxies/<name>` 热刷新；加 `--no-api` 只更新文件。定时刷新由 crontab 每小时第 17 分执行（`#MEOW-PROVIDER`），输出记入 `meow-mode/providers-cron.log`，脚本自身日志在 `/tmp/meow-providers.log`；拉取失败会保留旧 `provider_*.yaml`，不影响当前代理。订阅 URL 来自 `meow-mode/yamls-config-http.orig`，**此文件包含订阅 token，仅留设备，不入库、不外传**。换机场时只改该文件里的 `url:` 与刷新循环，再跑一次 `update-providers.sh`、`mk-yamls-file.sh` 与 `start.sh restart`。

### 4.2 规则集镜像与刷新

`yamls/config.yaml` 与 `yamls-config-http.orig` 中的 23 个 rule-provider 使用 `https://fastly.jsdelivr.net/`。本机直连 Cloudflare 系列镜像（`testingcf.jsdelivr.net` / `cdn.jsdelivr.net`）存在 TLS 超时或连接失败，`fastly.jsdelivr.net` 直连稳定（IPv4/IPv6 均正常，约 0.4–0.9s）。

- meow 的 http rule-provider 未配置 `proxy:` 时默认走 **DIRECT**；若某个镜像直连不稳定，可在对应 provider 后加 `proxy: 🚀 节点选择` 走代理拉取。
- 手动刷新单个规则集：`curl -X PUT 'http://127.0.0.1:9999/providers/rules/<name>' -H 'Authorization: Bearer 12345'`（204 成功）；查看状态：`GET /providers/rules`。失败的刷新会保留 `rule-providers/` 中的本地缓存，不影响分流。
- 修改镜像域名后需同时更新 `yamls-config-http.orig` 和 `yamls/config.yaml`，并通过 `PUT /configs?force=true` 热加载或 `start.sh restart` 生效。

### 4.3 热加载配置

不重启内核让配置生效（path 必须在 home 目录内）：

```sh
cp /tmp/ShellCrash/config.yaml /data/other_vol/ShellCrash/.run-config.yaml
curl -X PUT 'http://127.0.0.1:9999/configs?force=true' \
  -H 'Authorization: Bearer 12345' -H 'Content-Type: application/json' \
  -d '{"path":"/data/other_vol/ShellCrash/.run-config.yaml"}'
rm -f /data/other_vol/ShellCrash/.run-config.yaml
```

返回 204 即生效，旧连接会断开；注意 `PUT /configs` 不会执行 `clash_modify.sh.meow` 的合并/转换步骤，若改的是 `yamls/` 源文件，仍应 `start.sh restart` 让 ShellCrash 重新生成配置。

### 4.4 升级 meow 内核

始终用带 deadman 的流程，失败自动回退：

1. 下载对应架构的发布包（`aarch64-unknown-linux-musl`），核对官方 `.sha256`，解压得到 `meow`，上传到 `meow-mode/meow.new` 并 `chmod 755`。
2. 设备上校验：`sha256sum meow.new`、`meow.new -v`、`meow.new -t -d /data/other_vol/ShellCrash -f /tmp/ShellCrash/config.yaml`（应为 `Configuration test passed`、`rc=0`；仅剩节点级 `unknown keys` / `skip-cert-verify` 等无害告警）。
3. 备份旧内核：`gzip -c -9 meow-mode/meow > meow-mode/backup-v<旧版本>/meow.v<旧版本>.gz` 并记录 `.sha256`。
4. 替换并重启（保持硬链接）：

```sh
CR=/data/other_vol/ShellCrash; M=$CR/meow-mode
echo 1 > /tmp/meow_switch_arm; rm -f /tmp/meow_confirmed
/bin/sh "$M/deadman.sh" 120 >/dev/null 2>&1 &
/bin/ash "$CR/start.sh" stop
ln -f "$M/meow.new" "$M/meow"; chmod 755 "$M/meow"
rm -f "$CR/CrashCore.raw"; ln "$M/meow" "$CR/CrashCore.raw"
/bin/ash "$CR/start.sh" start
```

5. 按 3.3 验收，通过后 `touch /tmp/meow_confirmed`、`rm -f /tmp/meow_switch_arm`、`rm -f "$M/meow.new" /tmp/meow_confirmed`。
6. 回退旧版本：`start.sh stop` → `gzip -dc "$M/backup-v<旧版本>/meow.v<旧版本>.gz" > "$M/meow" && chmod 755 "$M/meow"` → 删 `CrashCore.raw` 并 `ln "$M/meow" "$CR/CrashCore.raw"` → `start.sh start`。

### 4.5 查看状态与日志

```sh
curl -s -H "Authorization: Bearer 12345" http://127.0.0.1:9999/version
curl -s -H "Authorization: Bearer 12345" 'http://127.0.0.1:9999/logbook?level=warning&limit=20'
curl -s -H "Authorization: Bearer 12345" 'http://127.0.0.1:9999/traffic/ledger?limit=1'
/bin/sh /data/other_vol/ShellCrash/tproxy_guard.sh check
```

- `/logbook` 记录引擎启动/重载、provider/规则更新等事件；`level=warning` 可快速定位规则集刷新失败。
- `/traffic/ledger` 数据文件在 `traffic/traffic.db`，可按天、主机、策略、接口查流量。
- 面板：`http://192.168.31.1:9999/ui`（secret `12345`）。

---

## 五、一键回退 / 应急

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

## 六、配置要点与特性

### 6.1 必须清理的 mihomo 遗留配置

`clash_modify.sh.meow` 在 `.meow_mode` 下自动处理，无需手工改生成配置：

| 项 | 位置 | 问题 | 处理 |
| --- | --- | --- | --- |
| `experimental: {ignore-resolve-fail: true, interface-name: en0}` | ShellCrash `set.yaml` 固定生成 | meow 不识别整个 `experimental` 块；`en0` 是 macOS 遗留 | 删除顶层行（meow 原生 `interface-name` 是顶层键，路由器不需要设） |
| 顶层 `use-system-hosts: true` | ShellCrash `hosts.yaml` 固定生成 | meow 要求 `use-system-hosts` 放在 `dns:` 内 | 在 `yamls/user.yaml` 的 `dns:` 里启用，并删除生成配置里的顶层行 |
| `dns.ipv6: true`、`dns.cache-algorithm: arc` | `yamls/user.yaml` | meow DNS 不识别（IPv6 开关在顶层 `ipv6: true`） | 从 `user.yaml` 删除 |
| 空 `authentication: [""]` | ShellCrash `set.yaml` 用空变量生成 | meow 把它当空认证列表 | 生成配置中删除（若设置了非空认证则保留） |
| `fakeipfilter_cn` / `fakeipfilter_!cn` 规则集 | `yamls/config.yaml`、`yamls-config-http.orig` | fake-ip 已关，未被引用却每天拉取 | 从配置与 `rule-providers/` 缓存中删除 |

清理后 `meow -t` 的顶层/DNS/嗅探告警为 **0**。

### 6.2 已启用的 meow 扩展

- **`sniffer:`（TLS/HTTP/QUIC 域名嗅探）**：`enable: true, timeout: 100, parse-pure-ip: true, override-destination: false, skip-domain: ['+.push.apple.com']`，端口 `TLS: [443, 8443]`、`HTTP: [80, 8080-8880]`、`QUIC: [443]`。
  - 作用：客户端走 DoH 或使用缓存 IP、DNS 反查表里没有域名时，仍能嗅出 SNI/Host 命中域名规则；不修改目标地址（`override-destination: false`）。
  - 验证方法：PC 上执行 `curl --resolve www.youtube.com:443:142.251.154.4 https://www.youtube.com/`（完全不经过路由器 DNS），查看 `GET /connections` 中该连接应包含 `sniffHost: "www.youtube.com"`、`rulePayload: "youtube_domain"` 及预期的 `chains`。
- **`connection-notes: true`**：meow 扩展，设计上用于 `GET /connections/{id}` 记录 DNS/规则匹配/拨号链路。配置已启用；TPROXY 连接上 `notes` 可能仍返回空数组（API 兼容、无副作用）。
- **`logbook` / `traffic-ledger`**：本机配置了 `external-controller`，两者默认开启；headless（无 API 端口）时默认关闭。
- 其它兼容可用的 API：`/statistics`、`/dns/results`、`/cache/dns/flush`、`/providers/rules`、`/listeners`、`/metrics`。

### 6.3 单域名直连 + 只屏蔽该域名 AAAA（以 opencode.ai 为例）

某些服务的免费额度会按「网络出口」统计，走共享机场出口容易被判超额；但家宽对该域名的 IPv6 直连又不通，客户端优先 IPv6 会超时/重置。此时可对**单个域名**同时做两件事，不影响其他域名的 IPv6 与代理分流：

1. **规则置顶直连**：`clash_modify.sh.meow` 在 `.meow_mode` 分支把 `DOMAIN-SUFFIX,opencode.ai,🟢 直连` 插到 `rules:` 首行（优先于 UDP443 REJECT 与 `my-direct` 等规则集），同步写入 `yamls/config.yaml`。出口保持家宽独立 IP。
2. **DNS 层只对该域名屏蔽 AAAA**：在 `yamls/user.yaml` 的 `dns:` 下用 meow 扩展 `response-rules` 返回 NODATA：

```yaml
  response-rules:
    - match: '+.opencode.ai'
      types: [AAAA]
      action: nodata
    - match: opencode.ai
      types: [AAAA]
      action: nodata
```

> 注意：PC 的 DNS 查询经 ShellCrash 的 `iptables -t nat` 被 REDIRECT 到 meow 的 `:1053`，**不经过 dnsmasq**，因此改 `/etc/config/dhcp` 的 `address=` 对 PC 无效；必须写在 meow 的 `dns.response-rules` 中（作用于 UDP DNS 监听与 TUN DNS 劫持路径）。

验证：`nslookup -type=AAAA opencode.ai 192.168.31.1` 无 AAAA 记录、A 记录正常，其他域名（如 `www.google.com`）AAAA 照常；`curl --noproxy '*' -m 10 -o /dev/null -w '%{http_code}\n' https://opencode.ai` 返回 200；`GET /connections` 中该域名连接为 `chains: ['DIRECT']`、`rule: DomainSuffix`、`rulePayload: opencode.ai`。

要撤销时，删掉 `clash_modify.sh.meow` 中该注入段、`yamls/config.yaml` 中对应规则行，以及 `user.yaml` 的 `response-rules`，然后 `start.sh restart`。

### 6.4 已知无害告警（不用处理）

- `unknown keys in proxy ...: alterId, cipher`：部分 vless 节点带 mihomo 遗留字段，meow 忽略；不要全局删 `cipher`，否则会误伤 ss 节点。
- `hysteria2[...]: skip-cert-verify is ignored because fingerprint is set`：节点自带证书指纹时以指纹为准，更安全。
- `flow: xtls-rprx-vision applies to TCP only`：说明类提示；本机已用规则拒绝非 CN 的 UDP 443（QUIC），客户端会回退 TCP。

### 6.5 按需启用 / 暂不启用

- `proxy-providers.<name>.lazy: true`：v0.33.0 起支持（空闲 provider 跳过周期探测，启动与成员变更时仍全量扫一次），需要省 CPU 时可按需启用并重启验证。
- `tun`：路由器继续用 ShellCrash iptables TPROXY，不需要 TUN。
- `enhanced-mode: fake-ip`：保持 `redir-host`，避免与 dnsmasq 现有链路变化。
- `dialer-proxy` 链式代理、MASQUE、WireGuard 等：当前订阅用不到。
- `prefer-h3`：需要构建带 `dns-quic` 特性，当前 release 未确认，不盲开。

### 6.6 收紧上游网段放行（自定义局域网 IPv4）

ShellCrash 默认从本机 `scope link` 路由自动识别「局域网网段」，会把 WAN 口所在的上游网段（如 `192.168.1.0/24`）也一并加入 `INPUT` 放行、DNS 重定向（`:1053`）与 TPROXY 源匹配范围。若上游网段里还有其它设备，可改用官方的自定义网段配置把它收紧到仅上游网关：

```sh
# configs/ShellCrash.cfg
cust_host_ipv4='192.168.31.0/24 192.168.1.1/32'
replace_default_host_ipv4=ON
```

`start.sh restart` 后由 `starts/fw_getlanip.sh` 生效，无需改动 ShellCrash 核心脚本；`INPUT`、`shellcrash_dns`、`shellcrash_mark` 三处同步收紧，而发往 `192.168.1.0/24` 的出站流量仍由 `reserve_ipv4`（`192.168.0.0/16`）跳过 TPROXY，行为不变。回退时删掉这两行并重启 ShellCrash。

---

## 七、常见问题

**Q1：为什么不能直接用 meow 的 `tproxy-port`？**
meow 顶层 `tproxy-port` 会启用它自带的 nftables 主机防火墙（本机 OpenWrt 18.06 没有 `nft` 命令），同时默认是 REDIRECT 语义；所以必须删掉顶层端口，改用 `listeners: type: tproxy + transparent: true + firewall: false`，由 ShellCrash 的 iptables TPROXY 规则接管。

**Q2：订阅为什么必须清洗？**
meow 对 `ech-opts` 会先做 ECH HTTPS DNS 查询，网络异常时每个节点阻塞 10 秒以上拖慢启动甚至起不来；hysteria2 节点里的 `up: null` / `down: null` 会被解析器直接拒绝。`update-providers.sh` 用 ASCII 规则剥离这两类字段后再写 `provider_*.yaml`。

**Q3：`update-providers.sh` 怎么更新订阅？**
见 4.1。订阅 URL 来自 `meow-mode/yamls-config-http.orig`，**此文件包含订阅 token，仅留设备，不入库、不外传**。

**Q4：监控端口和健康判据有什么变化？**
mihomo 模式守卫用 API `/version` 200 判断；meow 模式改为 `netstat` 检查 `:7893` 与 `:1053` 监听（API 端口 9999 若绑定失败不影响转发，仍可用 `curl /version` 人工确认）。面板地址仍是 `http://192.168.31.1:9999/ui`。

**Q5：怎么彻底回到纯 mihomo 并删除 meow？**
先 `force_mihomo.sh` 回退并确认 mihomo 正常，再删除 `/data/other_vol/ShellCrash/meow-mode/`、`provider_*.yaml`、`configs/.meow_mode`；`rule-providers/` 可留可删。

**Q6：升级 meow 怎么做？**
按 4.4 流程：上传新二进制为 `meow.new` → 核对 sha256 与 `-v`、`-t` 预检 → 旧内核 `gzip -9` 备份到 `meow-mode/backup-v<旧版本>/` → 武装 `deadman.sh 120` → `start.sh stop` → `ln -f meow.new meow` 并重建 `CrashCore.raw` 硬链接 → `start.sh start` → 120 秒内按 3.3 验收，通过后 `touch /tmp/meow_confirmed` 解除 deadman；失败自动回退 mihomo，旧内核可用备份还原。

**Q7：面板策略组顺序乱了、少了个「韩国自动」？**
- 顺序乱是 meow 自动生成的 `GLOBAL` 按名称 Unicode 排序（Zashboard 按 `GLOBAL.all` 下标渲染策略组）导致的，已在 `clash_modify.sh.meow` 的 `merger_yaml` 中显式声明 `GLOBAL`：`proxies: [🚀 节点选择, ♻️ 自动选择, 🇭🇰🇹🇼港台自动, 🇯🇵 日本自动, 🇰🇷 韩国自动, 🇸🇬 新加坡自动, 🇺🇸 美国自动, 🤖 AI, 🏞️ Instagram, 🎵 TikTok, 🪟 Microsoft, 🍏 Apple, 🐠 漏网之鱼]`，面板顺序即与 `yamls/config.yaml` 一致；增删策略组时同步改这一行。
- 不需要重启也可热生效：把带 `GLOBAL` 行的配置传到 `/data/other_vol/ShellCrash/.run-config.yaml`，`curl -X PUT 'http://127.0.0.1:9999/configs?force=true' -H 'Authorization: Bearer 12345' -H 'Content-Type: application/json' -d '{"path":"/data/other_vol/ShellCrash/.run-config.yaml"}'`（返回 204，旧连接会断开但配置立即生效，测完删除该文件）。
- 「韩国自动」是空组（`all: []`，当前 3 个机场都没有命中过滤的韩国节点），Zashboard 自动隐藏空组，所以面板显示 12 个策略组而非 13 个，属正常现象；不想要可在 `yamls/config.yaml` 删掉该组并从 `GLOBAL` 列表移除。
