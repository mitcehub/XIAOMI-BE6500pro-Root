#!/bin/sh
# 以纯净模式启动 ShellCrash 内核（不调用 fw_start，不改 iptables）
CRASHDIR=/data/other_vol/ShellCrash
# 先加载运行目录变量，否则 command.env 里的 $TMPDIR/$BINDIR 为空
. "$CRASHDIR"/libs/get_config.sh
[ -z "$BINDIR" -o -z "$TMPDIR" ] && . "$CRASHDIR"/init.sh >/dev/null 2>&1
export CRASHDIR
"$CRASHDIR"/starts/bfstart.sh || exit 1
. "$CRASHDIR"/configs/command.env
. "$CRASHDIR"/starts/start_legacy.sh
start_legacy "$COMMAND" 'shellcrash'
sleep 3
echo "pid=$(pidof CrashCore)"
netstat -ntlp 2>/dev/null | grep -E '7890|9999'
