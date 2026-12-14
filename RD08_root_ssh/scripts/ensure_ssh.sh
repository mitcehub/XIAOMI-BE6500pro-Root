#!/bin/sh
# /data/ssh/ensure_ssh.sh
# 由 fw3 include 在开机（及每次 firewall reload）时执行：确保 dropbear 在 22 端口运行。
# 关键事实：本机 dropbear v2017.75 编译死了 AuthorizedKeysFile=/etc/dropbear/authorized_keys，
# 而 /etc 是 ramfs，重启即丢 —— 所以每次都要从 /data/ssh 重新铺一遍。
# 回滚：uci delete firewall.ssh_boot; uci commit firewall; rm /data/ssh/ensure_ssh.sh

LOG=/data/ssh/ensure.log
KEY=/data/ssh/dropbear_rsa_host_key
AUTH=/data/ssh/authorized_keys
VENDOR_AUTH=/etc/dropbear/authorized_keys
DROPBEAR=/usr/sbin/dropbear

log() {
    [ -f "$LOG" ] && [ "$(wc -c < "$LOG")" -gt 102400 ] && mv -f "$LOG" "$LOG.1"
    echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"
}

# 1. 开机后 /root 是只读 squashfs，覆盖为 tmpfs
grep -qw /root /proc/mounts 2>/dev/null || mount -t tmpfs tmpfs /root 2>/dev/null
chmod 755 /root 2>/dev/null

# 2. 恢复公钥到两个位置：dropbear 真正读取的 /etc/dropbear，以及 /root/.ssh（兼容其他客户端）
if [ -f "$AUTH" ]; then
    mkdir -p /etc/dropbear 2>/dev/null
    cmp -s "$AUTH" "$VENDOR_AUTH" 2>/dev/null || cp -f "$AUTH" "$VENDOR_AUTH"
    chmod 600 "$VENDOR_AUTH" 2>/dev/null

    mkdir -p /root/.ssh 2>/dev/null
    chmod 700 /root/.ssh 2>/dev/null
    cmp -s "$AUTH" /root/.ssh/authorized_keys 2>/dev/null || cp -f "$AUTH" /root/.ssh/authorized_keys
    chmod 600 /root/.ssh/authorized_keys 2>/dev/null
fi

# 3. 已在监听则直接退出（pidof 与端口双条件）
if pidof dropbear >/dev/null 2>&1 && grep -q ':0016 ' /proc/net/tcp 2>/dev/null; then
    exit 0
fi

# 4. 启动
[ -f "$KEY" ] || exit 0
killall dropbear 2>/dev/null
sleep 1
$DROPBEAR -p 22 -r "$KEY"
log "dropbear started (pid $(pidof dropbear))"
echo "ssh started"
