#!/usr/bin/env python3
"""生成男女 AI 中文配音（edge-tts，MP3，Godot 4 原生可加载）。"""
import asyncio
import os
import edge_tts

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "GuandanPixel", "assets", "voice")
os.makedirs(OUT, exist_ok=True)

LINES = {
    "deal":      "开始发牌，请各位坐好咯",
    "play":      "我出牌",
    "pass":      "不要",
    "bomb":      "炸弹！炸翻全场！",
    "flush":     "同花顺！漂亮！",
    "joker":     "天王炸！谁与争锋！",
    "tribute":   "进贡啦，收下这张大牌吧",
    "return":    "还你一张，客气啦",
    "resist":    "抗贡！我可不怕你",
    "finish":    "我先走啦，队友加油！",
    "nice":      "这手打得太漂亮了！",
    "think":     "让我想想这局怎么打……",
    "levelup":   "升级成功，继续冲！",
    "win":       "我们赢啦！再来一局吧！",
    "lose":      "哎呀，这局惜败，下把翻盘！",
    "turn":      "轮到你出牌了",
    "report":    "报牌，十张以内",
    "borrow":    "借风出牌，我来领出",
}

VOICES = {
    "male_a":   "zh-CN-YunxiNeural",      # 年轻男声
    "male_b":   "zh-CN-YunjianNeural",    # 沉稳男声
    "female_a": "zh-CN-XiaoxiaoNeural",   # 活泼女声
    "female_b": "zh-CN-XiaoyiNeural",     # 温柔女声
}


async def synth(sem, voice_key, voice_name, line_key, text):
    path = os.path.join(OUT, f"{voice_key}_{line_key}.mp3")
    if os.path.exists(path) and os.path.getsize(path) > 500:
        return
    async with sem:
        for attempt in range(3):
            try:
                await edge_tts.Communicate(text, voice_name, rate="+8%").save(path)
                return
            except Exception as e:
                if attempt == 2:
                    print("FAIL", voice_key, line_key, e)
                await asyncio.sleep(0.6)


async def main():
    sem = asyncio.Semaphore(8)
    tasks = []
    for vk, vn in VOICES.items():
        for lk, text in LINES.items():
            tasks.append(synth(sem, vk, vn, lk, text))
    await asyncio.gather(*tasks)
    files = [f for f in os.listdir(OUT) if f.endswith(".mp3")]
    size = sum(os.path.getsize(os.path.join(OUT, f)) for f in files)
    print(f"VOICE DONE: {len(files)} files, {size/1024:.0f} KB")


if __name__ == "__main__":
    asyncio.run(main())
