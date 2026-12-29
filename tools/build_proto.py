#!/usr/bin/env python3
"""将像素图集、64 段男女配音与原型脚本打包为单文件可玩 HTML。"""
import base64
import os
import json

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "GuandanPixel", "assets")
SRC = os.path.join(ROOT, "prototype", "src")
OUT = os.path.join(ROOT, "prototype", "guandan_pixel.html")


def b64(path):
    with open(path, "rb") as f:
        return "data:image/png;base64," + base64.b64encode(f.read()).decode("ascii")


def voices():
    vdir = os.path.join(ASSETS, "voice")
    out = {}
    if os.path.isdir(vdir):
        for fn in sorted(os.listdir(vdir)):
            if fn.endswith(".mp3"):
                key = fn[:-4]
                with open(os.path.join(vdir, fn), "rb") as f:
                    out[key] = "data:audio/mpeg;base64," + base64.b64encode(f.read()).decode("ascii")
    return out


def read(name):
    with open(os.path.join(SRC, name), "r", encoding="utf-8") as f:
        return f.read()


def main():
    vb = voices()
    html = """<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>掼蛋像素局 · Guandan Pixel</title>
<style>
html,body{margin:0;padding:0;height:100%;background:#0b0b1c;display:flex;align-items:center;justify-content:center;overflow:hidden;font-family:"Microsoft YaHei",sans-serif}
#game{width:min(100vw,calc(100vh * 16 / 9));height:auto;image-rendering:pixelated;image-rendering:crisp-edges;box-shadow:0 0 0 4px #353562,0 18px 60px rgba(0,0,0,.7);cursor:pointer;user-select:none}
</style>
</head>
<body>
<canvas id="game" width="960" height="540"></canvas>
<input id="avatarFile" type="file" accept="image/*" style="display:none">
<script>
"""
    html += "window.CARDS_B64=" + json.dumps(b64(os.path.join(ASSETS, "cards.png"))) + ";\n"
    html += "window.AVATARS_B64=" + json.dumps(b64(os.path.join(ASSETS, "avatars.png"))) + ";\n"
    html += "window.UI_B64=" + json.dumps(b64(os.path.join(ASSETS, "ui.png"))) + ";\n"
    html += "window.VOICE_B64=" + json.dumps(vb, separators=(",", ":")) + ";\n</script>\n<script>\n"
    for fn in ["engine.js", "audio.js", "render.js", "main.js"]:
        html += "\n/* ==== " + fn + " ==== */\n" + read(fn) + "\n"
    html += "</script>\n</body>\n</html>\n"
    with open(OUT, "w", encoding="utf-8") as f:
        f.write(html)
    print(f"BUILT {os.path.relpath(OUT, ROOT)}  {len(html)/1024:.0f} KB  voices={len(vb)}")


if __name__ == "__main__":
    main()
