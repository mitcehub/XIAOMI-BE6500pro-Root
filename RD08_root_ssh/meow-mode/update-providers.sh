#!/bin/sh
# meow-mode 订阅刷新（RD08 / ShellCrash）
# 从 meow-mode/yamls-config-http.orig 提取 4 个订阅 URL -> 拉取
# -> 剥离 ech-opts / 清理 up|down: null -> 写 /data/other_vol/ShellCrash/provider_<name>.yaml
# -> 若 meow API 可用则热刷新 provider（PUT /providers/proxies/<name>）
# 用法: update-providers.sh [--no-api]
PATH=/usr/sbin:/usr/bin:/sbin:/bin:$PATH
export PATH

CRASHDIR=/data/other_vol/ShellCrash
M="$CRASHDIR/meow-mode"
SRC="$M/yamls-config-http.orig"
LOG=/tmp/meow-providers.log
UA='clash-verge/v1.7.7'

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"; }

[ -f "$SRC" ] || { echo "missing $SRC"; exit 1; }

# 剥离断网环境无法解析的 ECH 配置（meow 会对 ech-opts 做 HTTPS 记录查询，失败会阻塞启动、
# 且该节点 dial fail closed），并清理 up/down: null（meow 的 hysteria2 解析器拒收 null）。
strip_ech() {
    src=$1
    dst=$2
    sed -e 's/up: null, //g' -e 's/down: null, //g' \
        -e 's/, up: null//g' -e 's/, down: null//g' \
        -e 's/, ech-opts: {[^}]*}//g' -e 's/ech-opts: {[^}]*}, //g' \
        -e 's/ech-opts: {[^}]*}//g' \
        -e '/^[[:space:]]*up:[[:space:]]*null[[:space:]]*$/d' \
        -e '/^[[:space:]]*down:[[:space:]]*null[[:space:]]*$/d' \
        "$src" | \
    awk '
        BEGIN { skip = -1 }
        {
            if (skip >= 0) {
                if ($0 ~ /^[[:space:]]*$/) next
                match($0, /[^ ]/)
                cur = RSTART - 1
                if (cur > skip) next
                skip = -1
            }
            if ($0 ~ /^[[:space:]]*ech-opts:[[:space:]]*$/) {
                match($0, /[^ ]/)
                skip = RSTART - 1
                next
            }
            print
        }
    ' > "$dst"
}

fetch_one() {
    name=$1
    url=$(awk -v p="  $name:" '$0==p{f=1;next} f&&/^    url:/{sub(/^    url: */,""); gsub(/^"|"$/,""); print; exit} f&&/^  [^ ]/{exit}' "$SRC")
    if [ -z "$url" ]; then log "$name: no url in $SRC"; return 1; fi
    raw="$CRASHDIR/.meow-provider-$name.raw"
    tmp="$CRASHDIR/.meow-provider-$name.tmp"
    final="$CRASHDIR/provider_$name.yaml"
    if ! curl -fsSL --connect-timeout 10 --max-time 60 -A "$UA" "$url" -o "$raw" 2>/dev/null; then
        log "$name: fetch failed (keep existing)"
        rm -f "$raw"
        return 1
    fi
    if ! grep -q 'proxies:' "$raw"; then
        log "$name: payload has no proxies: (keep existing)"
        rm -f "$raw"
        return 1
    fi
    strip_ech "$raw" "$tmp"
    if ! grep -q 'proxies:' "$tmp"; then
        log "$name: cleaned payload invalid (keep existing)"
        rm -f "$raw" "$tmp"
        return 1
    fi
    chmod 600 "$tmp"
    mv -f "$tmp" "$final"
    log "$name: updated $(wc -c < "$final") bytes"
    rm -f "$raw"
    return 0
}

updated=''
for n in Airport_01 Airport_02 Airport_03 mitce; do
    fetch_one "$n" && updated="$updated $n"
done
log "updated:$updated"

if [ "$1" != "--no-api" ] && [ -n "$updated" ]; then
    SECRET=$(grep -m1 '^secret:' /tmp/ShellCrash/config.yaml 2>/dev/null | awk '{print $2}')
    [ -z "$SECRET" ] && SECRET=12345
    for n in $updated; do
        code=$(curl -s -o /dev/null -w '%{http_code}' -m 15 -X PUT -H "Authorization: Bearer $SECRET" "http://127.0.0.1:9999/providers/proxies/$n" 2>/dev/null)
        log "$n: API refresh HTTP $code"
    done
fi
exit 0
