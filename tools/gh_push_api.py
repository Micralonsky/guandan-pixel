#!/usr/bin/env python3
"""通过 GitHub Git Data API 推送本地仓库（绕过 git/https 协议层，代理不稳定时使用）。

用法：python tools/gh_push_api.py <repo> <branch>
"""
import base64
import json
import os
import ssl
import subprocess
import sys
import urllib.request
import urllib.parse

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
API = "https://api.github.com"


def api(method, path, token, data=None, raw=None, content_type="application/json"):
    url = API + path
    body = raw if raw is not None else (json.dumps(data).encode() if data is not None else None)
    req = urllib.request.Request(url, data=body, method=method, headers={
        "Authorization": "Bearer " + token,
        "Accept": "application/vnd.github+json",
        "User-Agent": "WorkBuddy-GitHub-Sync",
        "Content-Type": content_type,
    })
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    with opener.open(req, timeout=60) as r:
        txt = r.read().decode()
        return json.loads(txt) if txt else {}


def main():
    repo = sys.argv[1] if len(sys.argv) > 1 else "Micralonsky/guandan-pixel"
    branch = sys.argv[2] if len(sys.argv) > 2 else "master"
    with open(os.path.join(ROOT, "_tools", "gh_token.txt"), encoding="utf-8") as f:
        token = f.read().strip()

    # 1) 取远端 HEAD（仓库为空时不存在）
    parent = None
    try:
        ref = api("GET", "/repos/%s/git/ref/heads/%s" % (repo, branch), token)
        parent = ref["object"]["sha"]
    except urllib.error.HTTPError as e:
        if e.code != 409:
            raise
        print("remote repo is empty -> creating first commit")
    except Exception:
        pass
    print("parent=%s" % parent)

    # 2) 建 blob（内容已存在时 GitHub 返回 409，直接用本地 git 计算的 SHA 复用）
    files = subprocess.run(["git", "ls-files"], cwd=ROOT, capture_output=True,
                           text=True, check=True).stdout.split("\n")
    files = [f for f in files if f.strip()]
    tree = []
    for path in files:
        full = os.path.join(ROOT, path)
        if not os.path.isfile(full):
            continue
        with open(full, "rb") as f:
            content = f.read()
        local_sha = subprocess.run(["git", "hash-object", "-t", "blob", "--stdin"],
                                   cwd=ROOT, input=content,
                                   capture_output=True, check=True).stdout.decode().strip()
        try:
            b = api("POST", "/repos/%s/git/blobs" % repo, token,
                    data={"content": base64.b64encode(content).decode(),
                          "encoding": "base64"})
            sha = b["sha"]
        except urllib.error.HTTPError as e:
            if e.code != 409:
                raise
            sha = local_sha   # 已存在，复用同一 blob
        tree.append({"path": path, "mode": "100644", "type": "blob", "sha": sha})
        print("blob %s %s" % (sha[:7], path))

    # 3) 建 tree（完整 tree，不带 base_tree，避免与已有条目路径冲突）
    payload = {"tree": tree}
    try:
        tr = api("POST", "/repos/%s/git/trees" % repo, token, data=payload)
    except urllib.error.HTTPError as e:
        if e.code != 409:
            raise
        # base_tree 与新条目同路径 → 改用「以 HEAD 为基、只传差异」的方式重试
        payload = {"base_tree": parent, "tree": tree}
        tr = api("POST", "/repos/%s/git/trees" % repo, token, data=payload)
    print("tree=%s entries=%d" % (tr["sha"], len(tr.get("tree", []))))

    # 4) 建 commit
    msg = subprocess.run(["git", "log", "-1", "--pretty=%B"], cwd=ROOT,
                         capture_output=True, text=True).stdout.strip()
    cm = api("POST", "/repos/%s/git/commits" % repo, token, data={
        "message": msg or "update", "tree": tr["sha"],
        "parents": [parent] if parent else []})
    print("commit=%s" % cm["sha"])

    # 5) 更新 ref
    if parent:
        api("PATCH", "/repos/%s/git/refs/heads/%s" % (repo, branch), token,
            data={"sha": cm["sha"], "force": True})
    else:
        api("POST", "/repos/%s/git/refs" % repo, token,
            data={"ref": "refs/heads/" + branch, "sha": cm["sha"]})
    print("PUSH_OK %s -> %s" % (cm["sha"][:7], repo))


if __name__ == "__main__":
    main()
