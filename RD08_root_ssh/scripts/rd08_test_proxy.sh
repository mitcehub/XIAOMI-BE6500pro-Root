#!/bin/sh
for u in https://api.ipify.org https://www.cloudflare.com/cdn-cgi/trace https://ipinfo.io/ip https://www.youtube.com/generate_204; do
    echo -n "$u => "
    curl -x http://127.0.0.1:7890 -s -m 20 -o /dev/null -w "%{http_code}\n" "$u"
done
echo -n "ipify出口: "
curl -x http://127.0.0.1:7890 -s -m 20 https://api.ipify.org
echo
echo -n "trace: "
curl -x http://127.0.0.1:7890 -s -m 20 https://www.cloudflare.com/cdn-cgi/trace | grep -e ip= -e loc=
