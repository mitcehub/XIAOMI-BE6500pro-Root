#!/bin/sh
# meow 切换秒级 deadman：窗口内未 touch /tmp/meow_confirmed 则自动恢复 mihomo
# 用法: deadman.sh [窗口秒数，默认120]
PATH=/usr/sbin:/usr/bin:/sbin:/bin:$PATH
export PATH
CRASHDIR=/data/other_vol/ShellCrash
LOG="$CRASHDIR/tproxy_guard.log"
n=${1:-120}
i=0
while [ "$i" -lt "$n" ]; do
    sleep 1
    i=$((i + 1))
    [ -f /tmp/meow_confirmed ] && exit 0
    [ -f /tmp/meow_switch_arm ] || exit 0
done
[ -f /tmp/meow_confirmed ] && exit 0
[ -f /tmp/meow_switch_arm ] || exit 0
echo "[$(date '+%F %T')] MEOW_DEADMAN timeout ${n}s -> force_mihomo" >> "$LOG"
/bin/sh "$CRASHDIR/meow-mode/force_mihomo.sh" >> "$LOG" 2>&1
exit 0
