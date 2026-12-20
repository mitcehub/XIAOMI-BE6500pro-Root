#!/bin/sh
# 由 meow-mode/yamls-config-http.orig 生成 file-provider 版 /data/other_vol/ShellCrash/yamls/config.yaml
# 供 meow 使用（http provider 直接拉取会被 ech-opts / up:null 卡住，改由 update-providers.sh 预处理）
PATH=/usr/sbin:/usr/bin:/sbin:/bin:$PATH
export PATH
CRASHDIR=/data/other_vol/ShellCrash
M="$CRASHDIR/meow-mode"
SRC="$M/yamls-config-http.orig"
TMP="$M/yamls-config-file.tmp"

[ -f "$SRC" ] || { echo "missing $SRC"; exit 1; }

awk '
  /^proxy-providers:[[:space:]]*$/ { inprov = 1; print; next }
  inprov && /^[^[:space:]]/ { inprov = 0 }
  inprov && /^  [A-Za-z0-9_]+:[[:space:]]*$/ { name = $0; sub(/^  /, "", name); sub(/:.*/, "", name) }
  inprov && /^    type:[[:space:]]*http[[:space:]]*$/ { print "    type: file"; printf "    path: ./provider_%s.yaml\n", name; next }
  inprov && /^    url:[[:space:]]*/ { next }
  inprov && /^    proxy:[[:space:]]*/ { next }
  { print }
' "$SRC" > "$TMP" || exit 1

grep -q 'type: file' "$TMP" && grep -q 'path: ./provider_Airport_01.yaml' "$TMP" || { echo "convert failed"; rm -f "$TMP"; exit 1; }
cp -f "$TMP" "$CRASHDIR/yamls/config.yaml"
chmod 644 "$CRASHDIR/yamls/config.yaml"
rm -f "$TMP"
echo "yamls/config.yaml -> file providers ok"
