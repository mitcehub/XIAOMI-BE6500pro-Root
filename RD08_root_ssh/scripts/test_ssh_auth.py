#!/usr/bin/env python3
"""RD08 SSH 认证测试（paramiko）。

用法:
    python test_ssh_auth.py <host> <port> key <私钥路径>
    python test_ssh_auth.py <host> <port> pwd <密码>
"""
import sys

import paramiko


def try_auth(host, port, method, secret):
    t = paramiko.Transport((host, port))
    t.start_client(timeout=15)
    try:
        if method == "key":
            pkey = paramiko.RSAKey.from_private_key_file(secret)
            t.auth_publickey("root", pkey)
        else:
            t.auth_password("root", secret)
        chan = t.open_session(timeout=10)
        chan.exec_command("id; uname -m; cat /proc/xiaoqiang/secboot_enable")
        out = chan.makefile("rb").read().decode("utf-8", "replace")
        print("[OK] root shell:\n" + out)
    finally:
        t.close()


if __name__ == "__main__":
    host, port, method, secret = sys.argv[1], int(sys.argv[2]), sys.argv[3], sys.argv[4]
    try:
        try_auth(host, port, method, secret)
    except Exception as e:  # noqa: BLE001
        print(f"[FAIL] {type(e).__name__}: {e}")
