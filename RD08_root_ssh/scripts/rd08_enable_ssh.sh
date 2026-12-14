#!/bin/sh
# RD08（BE6500 Pro / 1.1.123）重启后恢复 root SSH —— 方案 A
# 由 miio_mpkg RPC 触发：/usr/sbin/miio_mpkg 的 _local.mpm_exec 以 root 执行
# 不写 nvram、不改固件、不碰安全启动；仅本次运行有效，重启后需再执行一次

# 1) /root 位于只读 squashfs，用 tmpfs 覆盖（已挂载则跳过）
grep -qw /root /proc/mounts 2>/dev/null || mount -t tmpfs tmpfs /root

# 2) tmpfs 默认 1777，dropbear 会静默忽略 world-writable 家目录下的 authorized_keys
chmod 755 /root

# 3) 还原公钥（公钥持久化在 /data/ssh/authorized_keys）
#    注意：本机 dropbear 编译死的路径是 /etc/dropbear/authorized_keys，
#    只放 /root/.ssh 不会生效；两处都铺一份。
mkdir -p /etc/dropbear
cp /data/ssh/authorized_keys /etc/dropbear/authorized_keys
chmod 600 /etc/dropbear/authorized_keys

mkdir -p /root/.ssh
cp /data/ssh/authorized_keys /root/.ssh/authorized_keys
chmod 600 /root/.ssh/authorized_keys

# 4) 启动 dropbear（v2017.75，只支持 RSA host key）
killall dropbear 2>/dev/null
sleep 1
/usr/sbin/dropbear -p 22 -r /data/ssh/dropbear_rsa_host_key

echo "ssh ready"
