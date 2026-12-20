#!/bin/sh
# 一键回退 meow -> mihomo（恢复原内核、原 clash_modify、原 yamls、原守卫、cache.db，再重启 ShellCrash）
# 用法: force_mihomo.sh [--redir]   （--redir 同时把模式改回 Redir）
PATH=/usr/sbin:/usr/bin:/sbin:/bin:$PATH
export PATH

CRASHDIR=/data/other_vol/ShellCrash
M="$CRASHDIR/meow-mode"
CFG="$CRASHDIR/configs/ShellCrash.cfg"
LOG="$CRASHDIR/tproxy_guard.log"

echo "[$(date '+%F %T')] FORCE_MIHOMO start ($1)" >> "$LOG"

# 停止 ShellCrash（清理防火墙规则与进程；meow 与 mihomo 进程名都是 CrashCore）
/bin/ash "$CRASHDIR/start.sh" stop >> "$LOG" 2>&1

# 恢复 mihomo 内核（备份可为普通文件 CrashCore.mihomo 或 gzip 压缩 CrashCore.mihomo.gz）
# 先写临时文件再原子替换 CrashCore.raw：CrashCore.raw 与 meow-mode/meow 是硬链接，直接 cp 会写穿同一 inode
rm -f "$CRASHDIR/.mihomo.raw.tmp"
if [ -f "$M/CrashCore.mihomo" ]; then
    cp -f "$M/CrashCore.mihomo" "$CRASHDIR/.mihomo.raw.tmp" && chmod 755 "$CRASHDIR/.mihomo.raw.tmp" \
        && mv -f "$CRASHDIR/.mihomo.raw.tmp" "$CRASHDIR/CrashCore.raw"
elif [ -f "$M/CrashCore.mihomo.gz" ]; then
    if gzip -dc "$M/CrashCore.mihomo.gz" > "$CRASHDIR/.mihomo.raw.tmp"; then
        chmod 755 "$CRASHDIR/.mihomo.raw.tmp"
        mv -f "$CRASHDIR/.mihomo.raw.tmp" "$CRASHDIR/CrashCore.raw"
    else
        rm -f "$CRASHDIR/.mihomo.raw.tmp"
        echo "[$(date '+%F %T')] gunzip CrashCore.mihomo.gz failed" >> "$LOG"
    fi
fi
rm -f "$CRASHDIR/.mihomo.raw.tmp"
chmod 755 "$CRASHDIR/CrashCore.raw" 2>/dev/null
# 恢复原始脚本/配置
[ -f "$M/clash_modify.sh.orig" ] && cp -f "$M/clash_modify.sh.orig" "$CRASHDIR/starts/clash_modify.sh"
[ -f "$M/yamls-config-http.orig" ] && cp -f "$M/yamls-config-http.orig" "$CRASHDIR/yamls/config.yaml"
[ -f "$M/tproxy_guard.sh.orig" ] && cp -f "$M/tproxy_guard.sh.orig" "$CRASHDIR/tproxy_guard.sh"
[ -f "$M/force_redir.sh.orig" ] && cp -f "$M/force_redir.sh.orig" "$CRASHDIR/force_redir.sh"
chmod 755 "$CRASHDIR/tproxy_guard.sh" "$CRASHDIR/force_redir.sh" "$CRASHDIR/starts/clash_modify.sh" 2>/dev/null
# 恢复 mihomo 的选择状态缓存
[ -f "$M/cache.db.mihomo.orig" ] && cp -f "$M/cache.db.mihomo.orig" "$CRASHDIR/cache.db"

# 移除 meow 模式标记与临时状态
rm -f "$CRASHDIR/configs/.meow_mode" /tmp/meow_switch_arm /tmp/meow_confirmed
# 清理残留的临时 config（下次启动重新生成）
rm -f /tmp/ShellCrash/config.yaml /tmp/ShellCrash/config.meow.yaml 2>/dev/null

if [ "$1" = "--redir" ] && [ -f "$CFG" ]; then
    sed -i 's/^redir_mod=.*/redir_mod=Redir/' "$CFG"
fi

/bin/ash "$CRASHDIR/start.sh" start >> "$LOG" 2>&1
sleep 2
pid=$(pidof CrashCore 2>/dev/null)
echo "[$(date '+%F %T')] FORCE_MIHOMO done: mode=$(sed -n 's/^redir_mod=//p' "$CFG" 2>/dev/null | head -1) core=$pid comm=$(cat /proc/$pid/comm 2>/dev/null)" >> "$LOG"
exit 0
