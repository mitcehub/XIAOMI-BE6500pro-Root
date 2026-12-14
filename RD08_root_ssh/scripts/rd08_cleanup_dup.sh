#!/bin/sh
# 清理重复实例与重复规则，统一为 firewall-include(boot.sh) 单一启动链路
CRASHDIR=/data/other_vol/ShellCrash

# 1) 禁止 init.sh 自动创建/启用 procd 服务，避免与 boot.sh 双启动
touch "$CRASHDIR"/.dis_startup

# 2) 停用当前 procd 服务
if [ -x /etc/init.d/shellcrash ]; then
    /etc/init.d/shellcrash stop >/dev/null 2>&1
    /etc/init.d/shellcrash disable >/dev/null 2>&1
fi

# 3) 清理全部防火墙规则与策略路由
sh "$CRASHDIR"/starts/fw_stop.sh >/dev/null 2>&1

# 4) 结束所有核心进程
for p in $(pidof CrashCore); do
    kill -9 "$p" 2>/dev/null
done
sleep 2

echo "残留核心=[$(pidof CrashCore)]"
echo "nat剩余=$(iptables -t nat -S | wc -l) mangle剩余=$(iptables -t mangle -S | wc -l)"
echo "iprule=$(ip rule | wc -l)"
echo "rc.d=$(ls /etc/rc.d 2>/dev/null | grep -c shellcrash)"
