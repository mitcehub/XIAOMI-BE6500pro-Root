#!/bin/sh
# ShellCrash 开机启动钩子（由 firewall include 调用，必须在后台运行，不能阻塞 fw3）
(
    CRASHDIR=/data/other_vol/ShellCrash
    [ -d "$CRASHDIR" ] || exit 0
    pidof CrashCore >/dev/null 2>&1 && exit 0
    # 等网络与 /data 就绪
    sleep 15
    # 加载运行目录变量，否则 command.env 里的 $TMPDIR/$BINDIR 为空
    . "$CRASHDIR"/libs/get_config.sh
    [ -z "$BINDIR" -o -z "$TMPDIR" ] && . "$CRASHDIR"/init.sh >/dev/null 2>&1
    export CRASHDIR
    # 每轮开机只尝试一次，避免上次失败标记永久阻止自启
    rm -f "$CRASHDIR"/.start_error
    "$CRASHDIR"/starts/bfstart.sh || exit 1
    . "$CRASHDIR"/configs/command.env
    . "$CRASHDIR"/starts/start_legacy.sh
    start_legacy "$COMMAND" 'shellcrash'
    # 等内核真正起来再跑 afstart，避免 afstart 抢跑误判启动失败
    i=0
    while [ "$i" -lt 20 ]; do
        pidof CrashCore >/dev/null 2>&1 && break
        sleep 1
        i=$((i + 1))
    done
    pidof CrashCore >/dev/null 2>&1 && "$CRASHDIR"/starts/afstart.sh
) >/dev/null 2>&1 &
exit 0
