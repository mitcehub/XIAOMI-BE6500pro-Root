#!/bin/sh
# 在 RD08 上直接调用 ShellCrash 的内核下载逻辑（等价于菜单 9 -> 2 -> 1）
CRASHDIR=/data/other_vol/ShellCrash

. "$CRASHDIR"/libs/get_config.sh
[ -z "$BINDIR" -o -z "$TMPDIR" ] && . "$CRASHDIR"/init.sh >/dev/null 2>&1
. "$CRASHDIR"/libs/set_config.sh
. "$CRASHDIR"/libs/check_cmd.sh
. "$CRASHDIR"/libs/web_get_bin.sh
. "$CRASHDIR"/libs/check_target.sh
. "$CRASHDIR"/libs/check_cpucore.sh
. "$CRASHDIR"/libs/core_tools.sh

check_cpucore
echo "cpucore=$cpucore BINDIR=$BINDIR TMPDIR=$TMPDIR"

crashcore=meta
zip_type=tar.gz
core_webget
rc=$?
echo "core_webget rc=$rc core_v=$core_v"

. "$CRASHDIR"/libs/get_config.sh
echo "cfg crashcore=$crashcore core_v=$core_v"
ls -lh "$BINDIR" 2>/dev/null | head -10
df -h "$CRASHDIR"
