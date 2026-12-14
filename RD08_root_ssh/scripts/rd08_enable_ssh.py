#!/usr/bin/env python3
"""RD08 重启后一键恢复 root SSH。

原理：/usr/sbin/miio_mpkg 在 0.0.0.0:38402 提供无认证 RPC，
`_local.mpm_exec` 会以 root 执行 params.cmd。
本脚本只调用设备上已持久化的 /data/ssh/enable_ssh.sh，不在本地拼长命令。

用法:
    python rd08_enable_ssh.py [host] [port]
默认: 192.168.31.1 38402
"""
import json
import random
import socket
import sys
import time

CMD = "sh /data/ssh/enable_ssh.sh"


def rpc(host, port, cmd, timeout=25.0):
    payload = json.dumps({
        # miio_mpkg 会丢弃重复 id，必须每次随机
        "id": random.randint(1000, 999999),
        "method": "_local.mpm_exec",
        "params": {"cmd": cmd},
    }, separators=(",", ":")).encode()
    s = socket.create_connection((host, port), timeout=timeout)
    s.settimeout(timeout)
    time.sleep(0.8)
    s.sendall(payload)
    data = b""
    try:
        while True:
            chunk = s.recv(4096)
            if not chunk:
                break
            data += chunk
            if data.endswith(b"}"):
                break
    except socket.timeout:
        pass
    finally:
        s.close()
    return data.decode("utf-8", "replace")


def main():
    host = sys.argv[1] if len(sys.argv) > 1 else "192.168.31.1"
    port = int(sys.argv[2]) if len(sys.argv) > 2 else 38402
    for attempt in range(1, 4):
        try:
            out = rpc(host, port, CMD)
        except OSError as e:
            out, err = "", e
            print(f"[{attempt}/3] 连接失败: {e}")
        else:
            if out:
                print(out)
                return 0
            print(f"[{attempt}/3] 无响应")
        time.sleep(2)
    return 1


if __name__ == "__main__":
    sys.exit(main())
