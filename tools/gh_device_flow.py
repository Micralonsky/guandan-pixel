#!/usr/bin/env python3
"""GitHub 设备码授权（绕过系统代理，直连 github.com）。

用法：python gh_device_flow.py
输出：一次性 user_code 写到 _tools/gh_device_code.txt，token 成功后写入 gh token store。
"""
import json
import os
import ssl
import time
import urllib.request
import urllib.parse

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "_tools")
CLIENT_ID = "178c6fc778ccc68e1d6a"
SCOPE = "repo workflow"

# 构建不带代理的 opener，直连 GitHub
_opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
_ctx = ssl.create_default_context()


def post(url, data):
    body = urllib.parse.urlencode(data).encode()
    req = urllib.request.Request(
        url, data=body,
        headers={"Accept": "application/json",
                 "User-Agent": "WorkBuddy-GitHub-Sync"})
    with _opener.open(req, timeout=30) as r:
        return json.loads(r.read().decode())


def main():
    info = post("https://github.com/login/device/code",
                {"client_id": CLIENT_ID, "scope": SCOPE})
    code = info["user_code"]
    with open(os.path.join(OUT, "gh_device_code.txt"), "w", encoding="utf-8") as f:
        f.write(code + "\n")
    print("USER_CODE=%s" % code)
    print("OPEN=https://github.com/login/device")
    device_code = info["device_code"]
    interval = int(info.get("interval", 5))
    deadline = time.time() + int(info.get("expires_in", 900))

    while time.time() < deadline:
        time.sleep(interval)
        try:
            res = post("https://github.com/login/oauth/access_token", {
                "client_id": CLIENT_ID,
                "device_code": device_code,
                "grant_type": "urn:ietf:params:oauth:grant-type:device_code",
            })
        except Exception as e:  # 网络抖动继续重试
            print("poll_error=%s" % e, flush=True)
            continue
        if "access_token" in res:
            token = res["access_token"]
            with open(os.path.join(OUT, "gh_token.txt"), "w", encoding="utf-8") as f:
                f.write(token)
            print("AUTH_OK token_len=%d" % len(token), flush=True)
            return
        err = res.get("error", "")
        print("status=%s" % err, flush=True)
        if err == "expired_token":
            print("EXPIRED", flush=True)
            return
    print("TIMEOUT", flush=True)


if __name__ == "__main__":
    main()
