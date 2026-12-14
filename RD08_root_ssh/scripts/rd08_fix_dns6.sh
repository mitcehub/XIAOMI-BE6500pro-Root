#!/bin/sh
F=/data/other_vol/ShellCrash/yamls/user.yaml

# 删除上一步被引号破坏的空键行
sed -i '/^fake-ip-range6:$/d' "$F"

# 在 fake-ip-range 之后补上 IPv6 fake-ip 网段
sed -i '/^  fake-ip-range: 198.18.0.1\/16$/a\  fake-ip-range6: fc00::/16' "$F"

sed -n 14,24p "$F"
