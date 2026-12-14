#!/bin/sh
# 安装 Zashboard 到 $CRASHDIR/ui（等价于菜单 9-4-1，但跳过交互）
CRASHDIR=/data/other_vol/ShellCrash
. "$CRASHDIR"/libs/get_config.sh
[ -z "$BINDIR" -o -z "$TMPDIR" ] && . "$CRASHDIR"/init.sh >/dev/null 2>&1
. "$CRASHDIR"/libs/web_get_bin.sh
. "$CRASHDIR"/libs/set_config.sh

db_type=zashboard
db_port=${db_port:-9999}
host=$(ubus call network.interface.lan status 2>&1 | grep '"address"' | grep -oE '[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}' | head -1)
[ -z "$host" ] && host=192.168.31.1
dbdir="$CRASHDIR/ui"
hostdir=":$db_port/ui"

echo "host=$host db_port=$db_port dbdir=$dbdir"
get_bin "$TMPDIR"/clashdb.tar.gz bin/dashboard/zashboard.tar.gz || exit 1
rm -rf "$dbdir"
mkdir -p "$dbdir"
tar -zxf "$TMPDIR"/clashdb.tar.gz -C "$dbdir" || exit 1
rm -f "$TMPDIR"/clashdb.tar.gz

# 把前端默认后端地址改成本机 9999
sed -i "s/127.0.0.1/$host/g" "$dbdir"/assets/*.js
sed -i "s/9090/$db_port/g" "$dbdir"/assets/*.js

# bfstart 依赖 ui/CNAME 判断是否需要复制到运行目录
[ -f "$dbdir"/CNAME ] || echo zashboard > "$dbdir"/CNAME

setconfig hostdir "'$hostdir'"
setconfig external_ui_url "https://github.com/Zephyruso/zashboard/releases/latest/download/dist-cdn-fonts.zip"

ls -l "$dbdir" | head -10
echo "-----"
ls "$dbdir"/assets | head -5
