#!/bin/sh
# 将 ShellCrash 内核切换为 meow（保留 mihomo 一键回退）
# 用法: /bin/sh switch_meow.sh [确认窗口秒数，默认120]
PATH=/usr/sbin:/usr/bin:/sbin:/bin:$PATH
export PATH

CRASHDIR=/data/other_vol/ShellCrash
M="$CRASHDIR/meow-mode"
CFG="$CRASHDIR/configs/ShellCrash.cfg"
LOG="$CRASHDIR/tproxy_guard.log"
WIN=${1:-120}

for f in "$M/meow" "$M/clash_modify.sh.meow" "$M/tproxy_guard.sh.meow" "$M/force_redir.sh.meow" \
         "$M/force_mihomo.sh" "$M/deadman.sh" "$M/update-providers.sh" "$M/mk-yamls-file.sh" \
         "$M/yamls-config-http.orig"; do
    [ -f "$f" ] || { echo "missing $f"; exit 1; }
done
[ -f "$M/CrashCore.mihomo" ] || [ -f "$M/CrashCore.mihomo.gz" ] || [ -f "$CRASHDIR/CrashCore.raw" ] || { echo "no mihomo core"; exit 1; }

# 1) 首次备份 mihomo 资产（原 CrashCore.raw 被 mv 为 CrashCore.mihomo；已存在 .gz 压缩备份时跳过）
if [ ! -f "$M/CrashCore.mihomo" ] && [ ! -f "$M/CrashCore.mihomo.gz" ]; then
    mv "$CRASHDIR/CrashCore.raw" "$M/CrashCore.mihomo" || { echo "move mihomo core failed"; exit 1; }
fi
[ -f "$M/clash_modify.sh.orig" ] || cp -f "$CRASHDIR/starts/clash_modify.sh" "$M/clash_modify.sh.orig"
[ -f "$M/yamls-config-http.orig" ] || cp -f "$CRASHDIR/yamls/config.yaml" "$M/yamls-config-http.orig"
[ -f "$M/tproxy_guard.sh.orig" ] || cp -f "$CRASHDIR/tproxy_guard.sh" "$M/tproxy_guard.sh.orig"
[ -f "$M/force_redir.sh.orig" ] || cp -f "$CRASHDIR/force_redir.sh" "$M/force_redir.sh.orig"
# 最新 mihomo 选择状态缓存（回退时恢复）
cp -f "$CRASHDIR/cache.db" "$M/cache.db.mihomo.orig" 2>/dev/null

# 记录 redir_mod=Tproxy（meow 仅用于 Tproxy）
if [ -f "$CFG" ]; then
    sed -i 's/^redir_mod=.*/redir_mod=Tproxy/' "$CFG"
    grep -q '^redir_mod=' "$CFG" || echo 'redir_mod=Tproxy' >> "$CFG"
fi
touch "$CRASHDIR/configs/.meow_mode"

# 2) 准备清洗后的 provider 文件（先复制已有基线，再尝试拉取最新；失败不阻塞）
if [ -d "$CRASHDIR/meow-test/providers" ]; then
    cp -f "$CRASHDIR/meow-test/providers/provider_"*.yaml "$CRASHDIR/" 2>/dev/null
fi
chmod 600 "$CRASHDIR/provider_"*.yaml 2>/dev/null
/bin/sh "$M/update-providers.sh" --no-api >> "$LOG" 2>&1

# 预热 rule-providers 缓存，缩短 meow 首次启动时间
if [ -d "$CRASHDIR/meow-test/home/rule-providers" ] && [ ! -d "$CRASHDIR/rule-providers" ]; then
    cp -r "$CRASHDIR/meow-test/home/rule-providers" "$CRASHDIR/rule-providers"
fi

# 3) 安装 meow 内核（仍叫 CrashCore.raw，软链 /tmp/ShellCrash/CrashCore 保持 comm=CrashCore）
#    CrashCore.raw 与 meow-mode/meow 用硬链接共用同一份 15.1MB 二进制（省 Flash）；硬链接失败再退回复制
rm -f "$CRASHDIR/.meow.raw.tmp"
if ln "$M/meow" "$CRASHDIR/.meow.raw.tmp" 2>/dev/null; then
    mv -f "$CRASHDIR/.meow.raw.tmp" "$CRASHDIR/CrashCore.raw"
else
    cp -f "$M/meow" "$CRASHDIR/.meow.raw.tmp" && chmod 755 "$CRASHDIR/.meow.raw.tmp" \
        && mv -f "$CRASHDIR/.meow.raw.tmp" "$CRASHDIR/CrashCore.raw"
fi
chmod 755 "$M/meow" "$CRASHDIR/CrashCore.raw" 2>/dev/null

# 4) 配置生成适配 + file provider 版 yamls
cp -f "$M/clash_modify.sh.meow" "$CRASHDIR/starts/clash_modify.sh"
chmod 755 "$CRASHDIR/starts/clash_modify.sh"
/bin/sh "$M/mk-yamls-file.sh" >> "$LOG" 2>&1

# 5) 安装 meow 兼容守卫（仅在 .meow_mode 存在时走 meow 分支）
cp -f "$M/tproxy_guard.sh.meow" "$CRASHDIR/tproxy_guard.sh"
cp -f "$M/force_redir.sh.meow" "$CRASHDIR/force_redir.sh"
chmod 755 "$CRASHDIR/tproxy_guard.sh" "$CRASHDIR/force_redir.sh"

# 6) 武装 deadman（秒级；未确认自动恢复 mihomo）
rm -f /tmp/meow_confirmed
echo 1 > /tmp/meow_switch_arm
echo "[$(date '+%F %T')] SWITCH -> meow, window=${WIN}s" >> "$LOG"
/bin/sh -c 'trap "" HUP; /bin/sh "$0" "$1" </dev/null >/dev/null 2>&1 &' "$M/deadman.sh" "$WIN"

# 7) 重启 ShellCrash
/bin/ash "$CRASHDIR/start.sh" restart >> "$LOG" 2>&1
sleep 2
pid=$(pidof CrashCore 2>/dev/null)
echo "switched: redir_mod=$(sed -n 's/^redir_mod=//p' "$CFG" | head -1) core=$pid comm=$(cat /proc/$pid/comm 2>/dev/null) window=${WIN}s"
echo "confirm:  touch /tmp/meow_confirmed"
echo "fallback: /bin/sh $M/force_mihomo.sh"
