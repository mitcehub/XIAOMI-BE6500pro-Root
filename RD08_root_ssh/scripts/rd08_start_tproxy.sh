#!/bin/sh
# 启动 ShellCrash 内核并注入透明代理防火墙规则（Tproxy）
CRASHDIR=/data/other_vol/ShellCrash
. "$CRASHDIR"/libs/get_config.sh
[ -z "$BINDIR" -o -z "$TMPDIR" ] && . "$CRASHDIR"/init.sh >/dev/null 2>&1
export CRASHDIR

rm -f "$CRASHDIR"/.start_error
"$CRASHDIR"/starts/bfstart.sh || exit 1

. "$CRASHDIR"/configs/command.env
. "$CRASHDIR"/starts/start_legacy.sh
start_legacy "$COMMAND" 'shellcrash'

i=0
while [ "$i" -lt 25 ]; do
    pidof CrashCore >/dev/null 2>&1 && break
    sleep 1
    i=$((i + 1))
done
if pidof CrashCore >/dev/null 2>&1; then
    echo "core pid=$(pidof CrashCore)"
    "$CRASHDIR"/starts/afstart.sh
    echo "afstart done"
else
    echo "启动失败"
    exit 1
fi
echo "--- 监听端口 ---"
netstat -ntlup 2>/dev/null | grep -E '7890|7892|7893|9999|1053'
echo "--- 策略路由 ---"
ip rule | head -8
echo "--- ip route table 100 ---"
ip route show table 100
echo "--- nat 跳转 ---"
iptables -t nat -S PREROUTING | grep -e shellcrash
echo "--- mangle 跳转 ---"
iptables -t mangle -S PREROUTING | grep -e shellcrash
