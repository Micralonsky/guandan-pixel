#!/usr/bin/env python3
"""生成掼蛋像素风素材图集：扑克牌、角色头像、UI 元素。
纯标准库写 PNG（RGBA8），调色板固定，像素完美，无抗锯齿。
牌面 80x112，采用 8x10 粗体像素字模，点数与花色高辨识度。
"""
import os
import struct
import zlib
from joker_face_data import JOKER_FACE, JOKER_PALETTE, JOKER_SIZE

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "GuandanPixel", "assets")
os.makedirs(ASSETS, exist_ok=True)

# ---------- 调色板 (Balatro 灵感 16 色) ----------
INK      = (18, 19, 43, 255)      # 深蓝黑
INK2     = (34, 35, 66, 255)
PANEL    = (53, 54, 98, 255)
PANEL_HI = (78, 80, 138, 255)
CREAM    = (248, 243, 224, 255)
SHADOW   = (150, 146, 176, 255)
RED      = (232, 72, 85, 255)
RED_DK   = (168, 42, 62, 255)
BLACK    = (28, 28, 48, 255)
GOLD     = (255, 209, 102, 255)
GOLD_DK  = (212, 146, 48, 255)
CYAN     = (78, 205, 196, 255)
PURPLE   = (160, 108, 213, 255)
GREEN    = (107, 203, 119, 255)
ORANGE   = (255, 159, 69, 255)
PINK     = (255, 138, 178, 255)
WHITE    = (255, 255, 255, 255)

# 8x10 粗体像素字模（2px 笔画，放大后依旧清晰易读）
FONT = {
    '2': ["01111110","11000011","00000011","00000110","00001100","00011000","00110000","01100000","11000011","01111110"],
    '3': ["01111110","11000011","00000011","00011110","00000110","00000110","00000011","00000011","11000011","01111110"],
    '4': ["00001110","00011110","00110110","01100110","11000110","11111111","11111111","00000110","00000110","00000110"],
    '5': ["11111111","11000000","11000000","11111110","00000011","00000011","00000011","00000011","11000011","01111110"],
    '6': ["01111110","11000011","11000000","11111110","11000011","11000011","11000011","11000011","11000011","01111110"],
    '7': ["11111111","00000011","00000110","00001100","00011000","00011000","00110000","00110000","00110000","00110000"],
    '8': ["01111110","11000011","11000011","01111110","11000011","11000011","11000011","11000011","11000011","01111110"],
    '9': ["01111110","11000011","11000011","11000011","01111111","00000011","00000011","00000110","11000110","01111100"],
    '0': ["01111110","11000011","11000011","11000011","11000011","11000011","11000011","11000011","11000011","01111110"],
    '1': ["00011000","00111000","00011000","00011000","00011000","00011000","00011000","00011000","00011000","01111110"],
    'J': ["00000111","00000011","00000011","00000011","00000011","11000011","11000011","11000011","11000110","01111100"],
    'Q': ["01111110","11000011","11000011","11000011","11000011","11011011","11001111","11000110","01111011","00001110"],
    'K': ["11000011","11000110","11001100","11011000","11110000","11110000","11011000","11001100","11000110","11000011"],
    'A': ["00111100","01100110","11000011","11000011","11111111","11111111","11000011","11000011","11000011","11000011"],
    # 大小王改用汉字「小」「大」（8x10 粗体点阵），不再显示 W / B
    'W': ["00011000","01011010","01011010","01011010","00011000","00011000","00011000","00011000","00111000","01100000"],  # 小（小王）
    'B': ["00011000","00011000","00011000","11111111","11111111","00111100","00111100","01100110","01100110","11000011"],  # 大（大王）
}

# 9x9 花色位图（粗实像素）
SUITS = {
    'H': [
        "000000000","001110011","011111111","111111111","111111111",
        "011111110","001111100","000111000","000010000",
    ],
    'D': [
        "000010000","000111000","001111100","011111110","111111111",
        "011111110","001111100","000111000","000010000",
    ],
    'S': [
        "000010000","000111000","001111100","011111110","111111111",
        "111111111","001111100","000111000","001110000",
    ],
    'C': [
        "000111000","000111000","011111110","111111111","011111110",
        "001011100","000111000","000111000","001110000",
    ],
}


def blank(w, h, color=(0, 0, 0, 0)):
    return [[color for _ in range(w)] for _ in range(h)]


def rect(img, x, y, w, h, color):
    for yy in range(max(0, y), min(len(img), y + h)):
        for xx in range(max(0, x), min(len(img[0]), x + w)):
            img[yy][xx] = color


def blit(img, x, y, pattern, color, scale=1, flip=False, outline=None):
    # 可选 1px 深色描边，提升数字对奶油底的辨识度
    if outline is not None:
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                if dx == 0 and dy == 0:
                    continue
                _blit_raw(img, x + dx, y + dy, pattern, outline, scale, flip)
    _blit_raw(img, x, y, pattern, color, scale, flip)


def _blit_raw(img, x, y, pattern, color, scale, flip):
    for r, row in enumerate(pattern):
        for c, ch in enumerate(row):
            if ch != '1':
                continue
            cc = (len(row) - 1 - c) if flip else c
            rr = (len(pattern) - 1 - r) if flip else r
            rect(img, x + cc * scale, y + rr * scale, scale, scale, color)


def paste(dst, src, x, y):
    for r, row in enumerate(src):
        for c, col in enumerate(row):
            if col[3] > 0 and 0 <= y + r < len(dst) and 0 <= x + c < len(dst[0]):
                dst[y + r][x + c] = col


def save_png(path, img):
    h, w = len(img), len(img[0])
    raw = bytearray()
    for row in img:
        raw.append(0)
        for col in row:
            raw.extend(col)
    def chunk(tag, data):
        return (struct.pack(">I", len(data)) + tag + data +
                struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff))
    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)
    print(f"wrote {os.path.relpath(path, ROOT)}  {w}x{h}")


CARD_W, CARD_H = 80, 112


def rank_pattern(rank):
    """10 用两位粗体数字绘制（17x10），其余点数沿用单字 8x10 字模。"""
    if rank == '10':
        return [FONT['1'][r] + '0' + FONT['0'][r] for r in range(10)]
    return FONT[rank]


def make_card(rank, suit, is_joker=False):
    img = blank(CARD_W, CARD_H)
    # 外框 + 卡纸
    rect(img, 0, 0, CARD_W, CARD_H, INK)
    rect(img, 2, 2, CARD_W - 4, CARD_H - 4, CREAM)
    rect(img, 2, CARD_H - 5, CARD_W - 4, 3, SHADOW)
    rect(img, CARD_W - 5, 2, 3, CARD_H - 4, SHADOW)
    rect(img, 4, 4, CARD_W - 8, CARD_H - 10, CREAM)
    # 内细线装饰
    rect(img, 5, 5, CARD_W - 10, 1, (226, 220, 200, 255))
    rect(img, 5, CARD_H - 8, CARD_W - 10, 1, (226, 220, 200, 255))

    if is_joker:
        big = GOLD if rank == 'B' else CYAN
        body = RED if rank == 'B' else PURPLE
        # 左上角大字 + 右下倒置
        blit(img, 6, 6, FONT[rank], body, 2, outline=CREAM)
        blit(img, CARD_W - 22, CARD_H - 26, FONT[rank], body, 2, True, outline=CREAM)
        # 王冠（大王金冠 / 小王青冠）
        crown = ["100010001", "110111011", "111111111", "011111110"]
        rect(img, 29, 13, 22, 12, INK)
        blit(img, 31, 15, crown, big, 2)
        rect(img, 31, 23, 18, 2, body)
        # 48x48 限色像素人像（由 make_joker_face.py 从照片量化）
        px0, py0 = 16, 30
        rect(img, px0 - 2, py0 - 2, JOKER_SIZE + 4, JOKER_SIZE + 4, INK)
        rect(img, px0 - 1, py0 - 1, JOKER_SIZE + 2, JOKER_SIZE + 2, big)
        palette_ix = "0123456789ABCDEFGHIJKLMNOPQ"
        for ry, row in enumerate(JOKER_FACE):
            for rx, ch in enumerate(row):
                c = JOKER_PALETTE[palette_ix.index(ch)]
                img[py0 + ry][px0 + rx] = (c[0], c[1], c[2], 255)
        # 底部主题装饰条
        rect(img, 16, 84, 36, 2, body)
        rect(img, 26, 89, 16, 2, big)
        return img

    color = RED if suit in ('H', 'D') else BLACK
    pat = rank_pattern(rank)
    pw = len(pat[0])
    # 左上角大点数 + 大花色 18x18（手牌重叠时露出区也能完整看到）
    blit(img, 6, 6, pat, color, 2, outline=CREAM)
    blit(img, 6, 29, SUITS[suit], color, 2)
    # 右下角倒置大点数 + 花色
    blit(img, CARD_W - 6 - pw * 2, CARD_H - 26, pat, color, 2, True, outline=CREAM)
    blit(img, CARD_W - 24, CARD_H - 47, SUITS[suit], color, 2, True)
    # 中央超大点数 + 中央大花色 27x27
    blit(img, (CARD_W - pw * 3) // 2, 36, pat, color, 3, outline=CREAM)
    blit(img, (CARD_W - 27) // 2, 70, SUITS[suit], color, 3)
    return img


def make_card_back():
    img = blank(CARD_W, CARD_H)
    rect(img, 0, 0, CARD_W, CARD_H, INK)
    rect(img, 2, 2, CARD_W - 4, CARD_H - 4, PANEL)
    rect(img, 5, 5, CARD_W - 10, CARD_H - 10, INK2)
    # 菱形格纹
    for y in range(6, CARD_H - 6, 8):
        for x in range(6, CARD_W - 6, 8):
            c = PURPLE if ((x + y) // 8) % 2 == 0 else PANEL_HI
            rect(img, x, y, 4, 4, c)
    # 中央金色菱形 + 王冠星
    cx, cy = CARD_W // 2, CARD_H // 2
    for dy in range(-18, 19):
        w = 18 - abs(dy)
        rect(img, cx - w, cy + dy, w * 2, 1, GOLD_DK)
    for dy in range(-14, 15):
        w = 14 - abs(dy)
        rect(img, cx - w, cy + dy, w * 2, 1, GOLD)
    blit(img, cx - 9, cy - 9, SUITS['S'], INK, 2)
    rect(img, 4, 4, CARD_W - 8, 2, GOLD)
    rect(img, 4, CARD_H - 6, CARD_W - 8, 2, GOLD)
    return img


def build_cards():
    # 图集 8列 x 7行 = 56 格, 每个 80x112 => 640x784
    cols, rows = 8, 7
    atlas = blank(CARD_W * cols, CARD_H * rows)
    ranks = ['2', '3', '4', '5', '6', '7', '8', '9', '10', 'J', 'Q', 'K', 'A']
    suits = ['S', 'H', 'C', 'D']
    layout = []
    idx = 0
    for r in ranks:
        for s in suits:
            card = make_card(r, s)
            x, y = (idx % cols) * CARD_W, (idx // cols) * CARD_H
            paste(atlas, card, x, y)
            layout.append({"key": r + s, "x": x, "y": y})
            idx += 1
    for jr in ['W', 'B']:
        card = make_card(jr, None, True)
        x, y = (idx % cols) * CARD_W, (idx // cols) * CARD_H
        paste(atlas, card, x, y)
        layout.append({"key": "JOKER_SMALL" if jr == 'W' else "JOKER_BIG", "x": x, "y": y})
        idx += 1
    back = make_card_back()
    x, y = (idx % cols) * CARD_W, (idx // cols) * CARD_H
    paste(atlas, back, x, y)
    layout.append({"key": "BACK", "x": x, "y": y})
    save_png(os.path.join(ASSETS, "cards.png"), atlas)
    return layout


# ---------- 像素角色头像 32x32 ----------
AVATAR_STYLES = [
    {"name": "male_blue",  "skin": (242, 198, 158, 255), "hair": (54, 72, 130, 255),
     "cloth": (64, 132, 214, 255), "accent": GOLD, "female": False},
    {"name": "male_brown", "skin": (226, 172, 128, 255), "hair": (92, 56, 42, 255),
     "cloth": (78, 180, 148, 255), "accent": CREAM, "female": False},
    {"name": "male_green","skin": (248, 208, 172, 255), "hair": (42, 42, 62, 255),
     "cloth": (167, 98, 214, 255), "accent": CYAN, "female": False},
    {"name": "female_pink","skin": (248, 204, 172, 255), "hair": (226, 92, 132, 255),
     "cloth": (255, 138, 178, 255), "accent": GOLD, "female": True},
    {"name": "female_purple","skin": (232, 180, 140, 255), "hair": (126, 76, 178, 255),
     "cloth": (78, 205, 196, 255), "accent": WHITE, "female": True},
    {"name": "female_orange","skin": (250, 214, 182, 255), "hair": (222, 118, 52, 255),
     "cloth": (255, 178, 86, 255), "accent": RED, "female": True},
]


def make_avatar(st):
    img = blank(32, 32)
    # 圆形像素框底
    rect(img, 4, 2, 24, 28, INK)
    rect(img, 2, 4, 28, 24, INK)
    rect(img, 4, 4, 24, 24, st["cloth"])
    # 衣服 + 领口
    rect(img, 7, 22, 18, 8, st["cloth"])
    rect(img, 13, 22, 6, 3, st["accent"])
    # 脖子
    rect(img, 13, 19, 6, 4, st["skin"])
    # 脸
    rect(img, 9, 8, 14, 12, st["skin"])
    rect(img, 10, 20, 12, 2, st["skin"])
    # 头发
    rect(img, 8, 5, 16, 5, st["hair"])
    rect(img, 7, 7, 3, 10, st["hair"])
    rect(img, 22, 7, 3, 10, st["hair"])
    if st["female"]:
        rect(img, 6, 12, 3, 12, st["hair"])
        rect(img, 23, 12, 3, 12, st["hair"])
        rect(img, 9, 5, 14, 2, st["hair"])
        rect(img, 11, 4, 10, 1, st["hair"])
        # 发饰
        rect(img, 21, 6, 3, 3, st["accent"])
    else:
        rect(img, 9, 7, 14, 3, st["hair"])
        rect(img, 11, 5, 10, 2, st["hair"])
    # 眼睛 + 嘴
    rect(img, 12, 13, 2, 3, INK)
    rect(img, 18, 13, 2, 3, INK)
    rect(img, 15, 17, 3, 1, RED_DK)
    # 脸颊
    rect(img, 10, 16, 2, 1, PINK)
    rect(img, 20, 16, 2, 1, PINK)
    return img


def build_avatars():
    atlas = blank(32 * len(AVATAR_STYLES), 32)
    for i, st in enumerate(AVATAR_STYLES):
        paste(atlas, make_avatar(st), i * 32, 0)
    save_png(os.path.join(ASSETS, "avatars.png"), atlas)


# ---------- UI 贴片 ----------
def build_ui():
    # 图集 128x96：包含 9-slice 面板(0,0,24,24)、按钮(32,0,48,20)、
    # 星/芯片(0,32,16,16)、炸弹(24,32,16,16)、王冠(48,32,16,16)、
    # 像素桌面纹理块(64,32,32,32)
    atlas = blank(128, 96)
    # 9-slice 面板 24x24
    rect(atlas, 0, 0, 24, 24, INK)
    rect(atlas, 2, 2, 20, 20, PANEL)
    rect(atlas, 3, 3, 18, 2, PANEL_HI)
    rect(atlas, 3, 3, 2, 18, PANEL_HI)
    rect(atlas, 3, 20, 18, 1, INK2)
    # 四角金钉
    for x, y in [(2, 2), (20, 2), (2, 20), (20, 20)]:
        rect(atlas, x, y, 2, 2, GOLD)
    # 按钮 48x20
    rect(atlas, 32, 0, 48, 20, INK)
    rect(atlas, 34, 2, 44, 16, PURPLE)
    rect(atlas, 34, 2, 44, 2, PINK)
    rect(atlas, 34, 16, 44, 2, INK2)
    rect(atlas, 36, 4, 3, 3, GOLD)
    rect(atlas, 73, 4, 3, 3, GOLD)
    # 星 16x16
    star = ["000010000","000010000","001111100","001111100","111111111",
            "011111110","001111100","001111100","011111110","110000011",
            "100000001","000000000"]
    blit(atlas, 0, 32, star, GOLD)
    # 炸弹 16x16
    rect(atlas, 24, 40, 9, 8, INK)
    rect(atlas, 25, 39, 7, 1, SHADOW)
    rect(atlas, 32, 37, 3, 3, ORANGE)
    rect(atlas, 34, 35, 2, 2, GOLD)
    rect(atlas, 33, 34, 1, 1, WHITE)
    # 王冠 16x16
    crown = ["100010001","110111011","111111111","111111111","011111110","011111110"]
    blit(atlas, 48, 38, crown, GOLD)
    rect(atlas, 49, 46, 14, 2, GOLD_DK)
    # 桌面纹理块 32x32（深蓝呢绒 + 暗菱格）
    for y in range(32):
        for x in range(32):
            c = INK2 if ((x // 4 + y // 4) % 2 == 0) else (28, 29, 56, 255)
            atlas[32 + y][64 + x] = c
    for y in range(0, 32, 8):
        for x in range(0, 32, 8):
            atlas[32 + y][64 + x] = PANEL
    save_png(os.path.join(ASSETS, "ui.png"), atlas)


if __name__ == "__main__":
    build_cards()
    build_avatars()
    build_ui()
