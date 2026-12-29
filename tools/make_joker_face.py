#!/usr/bin/env python3
"""把真人照片量化为 48x48 限色像素头像，并输出可嵌入 gen_assets.py 的索引矩阵。
用法：python tools/make_joker_face.py [照片路径]
"""
import os
import sys
from PIL import Image, ImageEnhance

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_SRC = None

# 游戏 16 主色 + 人像专用中间调，共 27 色（保持像素画限色质感）
PALETTE = [
    (18, 19, 43),    # 0 INK
    (34, 35, 66),    # 1 INK2
    (53, 54, 98),    # 2 PANEL
    (78, 80, 138),   # 3 PANEL_HI
    (248, 243, 224), # 4 CREAM
    (150, 146, 176), # 5 SHADOW
    (232, 72, 85),   # 6 RED
    (168, 42, 62),   # 7 RED_DK
    (28, 28, 48),    # 8 BLACK
    (255, 209, 102), # 9 GOLD
    (212, 146, 48),  # A GOLD_DK
    (78, 205, 196),  # B CYAN
    (160, 108, 213), # C PURPLE
    (107, 203, 119), # D GREEN
    (255, 159, 69),  # E ORANGE
    (255, 138, 178), # F PINK
    (94, 70, 60),    # G 深肤阴影
    (142, 104, 84),  # H 中暗肤
    (176, 132, 104), # I 中肤
    (214, 172, 138), # J 亮肤
    (242, 208, 178), # K 高光肤
    (34, 30, 34),    # L 黑帽
    (64, 58, 60),    # M 帽高光
    (104, 98, 90),   # N 灰衣暗
    (152, 146, 134), # O 灰衣亮
    (196, 116, 60),  # P 窗帘橙
    (186, 182, 174), # Q 墙灰
]
HEX = "0123456789ABCDEFGHIJKLMNOPQ"
SIZE = 48


def quantize(src: str, warmth: float) -> list:
    im = Image.open(src).convert("RGB")
    # 正方形裁切：聚焦脸部与帽子，弱化两侧墙/窗帘背景
    im = im.crop((385, 0, 955, 570))
    # 轻微提对比度与饱和度，让五官在小尺寸下依然利落
    im = ImageEnhance.Contrast(im).enhance(1.10)
    im = ImageEnhance.Color(im).enhance(1.10)
    # BOX 降采样：干净利落的像素平均，再最近邻放大做量化
    small = im.resize((SIZE, SIZE), Image.BOX)
    px = small.load()
    rows = []
    for y in range(SIZE):
        row = []
        for x in range(SIZE):
            r, g, b = px[x, y]
            r = min(255, max(0, int(r * (1.0 + warmth * 0.06))))
            g = min(255, max(0, int(g * (1.0 + warmth * 0.01))))
            b = min(255, max(0, int(b * (1.0 - warmth * 0.06))))
            best = 0
            bd = 1e18
            for i, (pr, pg, pb) in enumerate(PALETTE):
                dr, dg, db = r - pr, g - pg, b - pb
                d = dr * dr * 0.9 + dg * dg * 1.1 + db * db * 0.9
                if d < bd:
                    bd, best = d, i
            row.append(HEX[best])
        rows.append("".join(row))
    return rows


def render_preview(rows_big: list, rows_small: list):
    """生成 3x 放大对照预览（大王 / 小王）"""
    W = SIZE * 6 * 2 + 50
    out = Image.new("RGB", (W, SIZE * 6 + 50), (18, 18, 40))
    for k, rows in enumerate((rows_big, rows_small)):
        ox = 10 + k * (SIZE * 6 + 20)
        for y, row in enumerate(rows):
            for x, ch in enumerate(row):
                c = PALETTE[HEX.index(ch)]
                for dy in range(6):
                    for dx in range(6):
                        out.putpixel((ox + x * 6 + dx, 34 + y * 6 + dy), c)
    out.save(os.path.join(ROOT, "_tools", "joker_face_preview.png"))
    print("preview -> _tools/joker_face_preview.png")


if __name__ == "__main__":
    src = sys.argv[1] if len(sys.argv) > 1 else DEFAULT_SRC
    if not src or not os.path.isfile(src):
        print("用法: python tools/make_joker_face.py <照片路径>")
        raise SystemExit(1)
    face = quantize(src, +0.25)
    render_preview(face, face)
    out_py = os.path.join(ROOT, "tools", "joker_face_data.py")
    with open(out_py, "w", encoding="utf-8") as f:
        f.write("# 由 tools/make_joker_face.py 从用户照片量化生成，48x48 限色像素矩阵\n")
        f.write("JOKER_SIZE = 48\n")
        f.write("JOKER_PALETTE = " + repr(PALETTE) + "\n")
        f.write("JOKER_FACE = [\n" + "".join('    "%s",\n' % r for r in face) + "]\n")
    print("data -> tools/joker_face_data.py")
