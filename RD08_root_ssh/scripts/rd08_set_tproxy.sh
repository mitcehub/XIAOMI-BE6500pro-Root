#!/bin/sh
# 切换为 路由器模式 + Tproxy 透明代理（TCP+UDP 全量进内核）
# 保持 cn_ip_route=OFF（防火墙层不绕过大陆），common_ports=OFF（所有端口都劫持）
CRASHDIR=/data/other_vol/ShellCrash
CFG="$CRASHDIR/configs/ShellCrash.cfg"

cp -f "$CFG" "$CFG.bak.before_tproxy"

sed -i 's/^firewall_area=.*/firewall_area=1/' "$CFG"
sed -i 's/^redir_mod=.*/redir_mod=Tproxy/' "$CFG"
sed -i '/^common_ports=/d; /^quic_rj=/d; /^cn_ip_route=/d; /^ipv6_redir=/d' "$CFG"
{
    echo 'common_ports=OFF'
    echo 'quic_rj=OFF'
    echo 'cn_ip_route=OFF'
} >>"$CFG"

grep -n -e firewall_area -e redir_mod -e common_ports -e quic_rj -e cn_ip_route "$CFG"
echo "--- 备份: $CFG.bak.before_tproxy"
