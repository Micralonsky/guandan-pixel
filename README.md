# 掼蛋像素局 · Guandan Pixel

像素风掼蛋棋牌游戏，两套可独立运行的实现：

| 目录 | 说明 |
| --- | --- |
| `GuandanPixel/` | **Godot 4.3 工程**（完整版，支持局域网 / 互联网中继联机、男女性别配音、本地图片头像） |
| `prototype/` | **浏览器单文件原型**（`guandan_pixel.html`，双击即玩，无需安装） |
| `tools/` | 资产生成与打包脚本（像素图集、男女配音、单文件 HTML、GitHub 授权） |

---

## 一、快速开始

### 浏览器原型（最快）
直接用浏览器打开 `prototype/guandan_pixel.html`，大厅里选模式、配置 AI，点「开始牌局」即可。

### Godot 4.3 工程
1. 下载安装 [Godot 4.3](https://godotengine.org/download)（标准版即可）。
2. 用 Godot 打开 `GuandanPixel/project.godot`。
3. 运行（`F5`）。大厅中选择对战模式与 AI 配置后开局。

命令行自检（无需图形界面）：

```bash
godot --headless --path GuandanPixel --quit-after 1800 -- --verify   # 规则与流程自检
godot --headless --path GuandanPixel --quit-after 5400 -- --smoke    # 完整对局冒烟测试
```

---

## 二、游戏规则

4 人两副牌（108 张，每人 27 张），面对面同队，**逆时针**出牌，先打过 A 级的一方获胜。

### 牌点大小
`大王 > 小王 > 级牌 > A > K > Q > J > 10 > 9 > … > 3 > 2`
（当前级牌从 2 起逐级打到 A，级牌是普通牌点中最大的。）

### 十种牌型
单张 / 对子 / 三同张 / 三带二 / 三连对 / 钢板 / 顺子 / 炸弹 / 同花顺 / 四大天王。

- **顺子**：恰好 5 张连续牌，`A2345` 到 `10JQKA`；A 可作最小牌（`A2345`、`AA2233`、`AAA222`），也可接在 K 后（`10JQKA`、`QQKKAA`、`KKKAAA`）。
- **三连对**：3 个连续对子，如 `334455`。
- **钢板**：2 组连续三张，如 `333444`。
- **炸弹**：4 张及以上同点数牌。
- **同花顺**：同花色的 5 张连续牌。
- **四大天王**：两副牌的 4 张王，最大牌型。

### 大小链
`四大天王 > 6 张及以上炸弹 > 同花顺 > 5 张炸弹 > 4 张炸弹 > 普通牌型`

普通牌型必须同型同长度才能压制，按主要牌点强度比较（级牌 > A > … > 2）。

### 关键流程
- **首局**：翻出一张牌，抓到者先出；此后由上一副牌头游的下家先出。
- **报牌**：手中剩余 10 张及以下时，报出剩余张数。
- **接风**：一名玩家出完最后一手且其余各家都不压时，由其队友接过出牌权领出下一圈。
- **升级**：头游所在队伍按队友名次升级（头游+二游 +3 级、+三游 +2 级、+末游 +1 级）；打 A 时必须**双下**才能过 A 获胜。
- **进贡还贡**：第 2 局起，双下时三游→二游、末游→头游进贡；单下时末游→头游进贡。进贡方持两张大王可**抗贡**。受贡方还一张不超过 10 的牌。
- **结束条件**：同一队两人先后出完，本局立即结束，未打完的牌在结算界面亮出。

> 本项目为**无百搭**版本：红桃级牌按普通级牌参与牌型，不作为逢人配使用。

---

## 三、功能特性

- 4 座位配置：昵称、男/女（影响配音音色）、AI / 真人切换、性格（稳健 / 激进 / 炸弹狂）。
- 6 款内置像素头像，**支持上传本地图片**作为头像（居中裁切 → 32×32 → 32 色像素化）。
- 男女中文配音：出牌、报牌、借风、胜负等场景语音。
- 芯片音效与像素特效（参考 Balatro 的表现风格）。
- 结算界面：头游 / 二游 / 三游 / 末游、进贡提示、剩余手牌一览、升级确认。
- 局内提示：喝茶（已出完）、报牌张数、级牌与强度链说明。

---

## 四、联机

| 模式 | Godot 工程 | 浏览器原型 |
| --- | --- | --- |
| 单人（3 AI） | ✅ | ✅ |
| 局域网 | ✅ TCP 7088 | 需自建服务 |
| 互联网 | ✅ 中继服务器（`DedicatedServer.tscn`） | 房间码 + 同浏览器多标签演示 |

Godot 工程的联机模块位于 `GuandanPixel/scripts/autoload/net.gd`，房主为权威端（authority），客户端同步手牌与牌桌状态。

---

## 五、目录结构

```
GuandanPixel/
  project.godot            # Godot 工程配置
  scenes/                  # Main / Lobby / Table / Card / Seat / DedicatedServer
  scripts/
    autoload/
      rules.gd             # 牌型判定、大小链、级牌强度
      ai_player.gd         # AI 出牌决策
      game_state.gd        # 对局状态机（发牌 / 出牌 / 报牌 / 进贡 / 升级）
      net.gd               # 局域网 + 中继联机
      voice.gd             # 配音
      audio_fx.gd          # 芯片音效
      pixel_fx.gd          # 像素特效
      avatar_util.gd       # 本地图片头像像素化
    lobby.gd / table.gd / seat.gd / card.gd
    result_overlay.gd      # 结算与升级确认弹窗
    selftest.gd            # --verify 规则自检
  assets/                  # 像素图集 + 72 段配音

prototype/
  src/engine.js            # 规则引擎 + AI（与 rules.gd 同构）
  src/main.js / render.js / audio.js
  guandan_pixel.html       # 单文件可玩原型（内嵌图集与配音）

tools/
  gen_assets.py            # 生成 cards.png / avatars.png / ui.png
  gen_voice.py             # edge-tts 生成男女配音
  build_proto.py           # 打包单文件 HTML
  gh_device_flow.py        # GitHub 设备码授权（绕过系统代理）
```

---

## 六、重新生成资源

```bash
python tools/gen_assets.py     # 重绘像素牌面 / 头像 / UI 图集
python tools/gen_voice.py      # 重新生成配音（需 edge-tts）
python tools/build_proto.py    # 重新打包单文件 HTML
```

图集与配音均为脚本生成，改动生成脚本后重跑即可，无需手工绘制。

---

## 七、许可

代码与美术资源仅供个人学习与娱乐使用。小丑牌（Balatro）为 LocalThunk 工作室作品，本项目仅参考其特效与音效的表现风格，未包含其任何原始素材。
