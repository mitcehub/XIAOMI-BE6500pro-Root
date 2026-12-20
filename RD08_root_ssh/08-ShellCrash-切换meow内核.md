# RD08 ShellCrash 切换 meow 内核教程（保留 mihomo 一键回退）

> 适用设备：Xiaomi BE6500 Pro（RD08，192.168.31.1）· 固件 1.1.123
> 前置：已完成 [07-ShellCrash-Tproxy配置.md](07-ShellCrash-Tproxy配置.md)，ShellCrash 以 `Tproxy` + mihomo 稳定运行
> 结果：ShellCrash 外壳 / 防火墙 / DNS / 守卫 / 面板全部不变，仅把 `CrashCore.raw` 从 mihomo 换成 meow-rs v0.32.0（仍以 `CrashCore` 名字运行，`pidof CrashCore`、`killall CrashCore` 天然兼容）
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
| API | `/version` 返回 `v1.19.35` | `/version` 返回 `{"version":"v0.32.0","meta":true}`；`/proxies`、`/providers/proxies`、`/rules`、PUT 选组均兼容 Zashboard / ShellCrash `web_save`/`web_restore` |
| 策略组顺序（Zashboard 面板） | 自动创建的 `GLOBAL.all` 保持配置顺序 | meow 自动生成的 `GLOBAL.all` **按名称 Unicode 排序**（主策略组置顶），而 Zashboard 按 `GLOBAL.all` 下标排策略组，面板会变成「漏网之鱼、自动选择、各区域自动…节点选择」的乱序；`clash_modify.sh.meow` 在 `merger_yaml` 里显式补一个 `GLOBAL` 策略组（按 `yamls/config.yaml` 顺序列出 13 个策略组），跳过 meow 自动生成，面板即恢复原顺序 |

---

## 二、目录与文件说明

设备侧 `/data/other_vol/ShellCrash/`：

| 路径 | 作用 |
| --- | --- |
| `CrashCore.raw` | 当前内核（meow，15.1MiB）；与 `meow-mode/meow` 是硬链接（同一 inode，`links=2`），只占一份空间 |
| `meow-mode/meow` | meow 原件（15.1MiB；`switch_meow.sh` 用硬链接装到 `CrashCore.raw`，硬链接失败才回退 `cp`） |
| `meow-mode/CrashCore.mihomo.gz` | gzip -9 压缩备份的 mihomo 原件（19.6MiB，压缩前 54.7MiB，省约 35MiB；解压后 sha256 `482a2c247334e892356598d956d492067d100cc7cc874145b0e0c96e4529db13`，与 PC 本地 `bak20261219` 里原件一致）；`force_mihomo.sh` 用 `gzip -dc` 解压到临时文件后原子替换 `CrashCore.raw` |
| `meow-mode/clash_modify.sh.meow` | 已加入 `.meow_mode` 分支的 `starts/clash_modify.sh`：跳过 `redir-port/tproxy-port`、在 `split_and_customize_yaml_parts` 写入 `listeners`（经 `test_yaml` 用 `meow -t` 预检）、在 `merger_yaml` 转换 `?proxy=` 并显式声明 `GLOBAL` 策略组固定面板顺序 |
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
# meow 原件（来自 meow-rs v0.32.0 aarch64-musl 发布包，sha256 19577abdcef26c4b09bbf4825ddfba5849044b1eb72d2759f6f08a62cf10e773）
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
# {"version":"v0.32.0","meta":true}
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
- `/version` 返回 `v0.32.0; meta:true`；`providers`：Airport_01=55、Airport_02=110、Airport_03=49、mitce=2
- `tproxy_guard.sh check`：`mode=Tproxy core=... bad=[]`；`bridge-nf-call-iptables/ip6tables` 仍为 `0 0`
- PC：baidu 200 / gstatic 204 / google 204 / github 200 / youtube 200（含 IPv6 直连与代理），DNS 返回真实 IP
- 分组选择保持：🚀 节点选择=🇭🇰🇹🇼港台自动、🤖 AI=🇺🇸 美国自动、TikTok/Instagram/DIRECT 各就各位
- 内存：meow RSS ≈ 48–52MB；`/data/other_vol` 剩余约 78MB（已清理临时 `meow-test/`）
- **2026-12-20 17:09 空间优化后复测**：`CrashCore.mihomo` 54.7MiB 改为 `CrashCore.mihomo.gz` 19.6MiB（`gzip -9`，解压 sha256 一致），`CrashCore.raw` 与 `meow-mode/meow` 改硬链接（同 inode `links=2`）；`/data/other_vol/ShellCrash` 从 96.6MiB 降到 46.3MiB，`/data/other_vol` 可用从 78.2MiB 升到约 103.5MiB。`start.sh restart` 后 `pid=CrashCore`、`/version` v0.32.0、`bad=[]`、4 个 provider 正常、GLOBAL 顺序保持、分组选择未丢，PC baidu 200 / gstatic 204 / google 204 / github 200，meow RSS 40–53MB

---

## 六、常见问题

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
把新的 meow 二进制覆盖到 `meow-mode/meow` 与 `CrashCore.raw`（先 `meow -t` 预检配置），`start.sh restart` 后在 120 秒内按 3.3 验收，通过 `touch /tmp/meow_confirmed`；失败自动回退。

**Q7：面板策略组顺序乱了、少了个「韩国自动」？**
- 顺序乱是 meow 自动生成的 `GLOBAL` 按名称 Unicode 排序（Zashboard 按 `GLOBAL.all` 下标渲染策略组）导致的，已在 `clash_modify.sh.meow` 的 `merger_yaml` 中显式声明 `GLOBAL`：`proxies: [🚀 节点选择, ♻️ 自动选择, 🇭🇰🇹🇼港台自动, 🇯🇵 日本自动, 🇰🇷 韩国自动, 🇸🇬 新加坡自动, 🇺🇸 美国自动, 🤖 AI, 🏞️ Instagram, 🎵 TikTok, 🪟 Microsoft, 🍏 Apple, 🐠 漏网之鱼]`，面板顺序即与 `yamls/config.yaml` 一致；增删策略组时同步改这一行。
- 不需要重启也可热生效：把带 `GLOBAL` 行的配置传到 `/data/other_vol/ShellCrash/.run-config.yaml`，`curl -X PUT 'http://127.0.0.1:9999/configs?force=true' -H 'Authorization: Bearer 12345' -H 'Content-Type: application/json' -d '{"path":"/data/other_vol/ShellCrash/.run-config.yaml"}'`（返回 204，旧连接会断开但配置立即生效，测完删除该文件）。
- 「韩国自动」是空组（`all: []`，4 个机场当前都没有命中过滤的韩国节点），Zashboard 自动隐藏空组，所以面板显示 12 个策略组而非 13 个，属正常现象；不想要可在 `yamls/config.yaml` 删掉该组并从 `GLOBAL` 列表移除。
