extends Node
class_name GuandanRules
## 掼蛋规则引擎（Godot 4.x）—— 无百搭版
## 两副牌 108 张，每人 27 张；红桃级牌按普通级牌处理，不再作逢人配。
##
## 牌点强度（当前级牌 lv）：大王 22 > 小王 21 > 级牌 20 > A 14 > K 13 > ... > 3 > 2
##
## 十种牌型（7 种普通 + 炸弹 + 同花顺 + 四大天王）：
##   单张 / 对子 / 三同张 / 三带对 / 三连对 / 钢板 / 顺子(恰好5张) /
##   炸弹(4张及以上同点) / 同花顺(恰好5张) / 四大天王(2小王+2大王)
## 顺子、三连对、钢板中的 A 可作最小牌：A2345 / AA2233 / AAA222；
## 也可接在 K 后：10JQKA / QQKKAA / KKKAAA。
##
## 大小链：四大天王 > 6+张炸弹 > 5张同花顺 > 5张炸弹 > 4张炸弹 > 7种普通牌型
##
## 牌 id 编码：(copy << 10) | (suit << 7) | rank，copy=0/1 区分两副牌；
## suit 0=黑桃 1=红桃 2=梅花 3=方块；rank 2..14 (11=J 12=Q 13=K 14=A)；
## 小王 512 / 大王 513（按 copy 加上偏移），保证 108 张牌 id 全局唯一。

enum Type {
	NONE,
	SINGLE,          # 1 单张
	PAIR,            # 2 对子 44
	TRIPLE,          # 3 三同张 666
	FULL_HOUSE,      # 4 三带对 666+77
	DOUBLE_TRIPLE,   # 5 三连对 334455 / AA2233
	STEEL_PLATE,     # 6 钢板 333444 / AAA222
	STRAIGHT,        # 7 顺子（恰好 5 张）
	BOMB,            # 8 炸弹（4 张及以上同点）
	FLUSH_STRAIGHT,  # 9 同花顺（恰好 5 张）
	JOKER_BOMB,      # 10 四大天王（两副牌的 4 张王）
}

const SMALL_JOKER := 512
const BIG_JOKER := 513
const POWER_LEVEL := 20
const POWER_SMALL_JOKER := 21
const POWER_BIG_JOKER := 22
const RANK_CHARS := ["0", "0", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "A"]
const SUIT_CHARS := ["S", "H", "C", "D"]
## 顺子类牌型的合法逻辑序列：1 代表 A 当最小牌（实际牌点 14），其余为常规牌点
## 完整覆盖 2..10 起点：顺子 A2345/23456/34567/.../10JQKA
##                      三连对 AA2233/223344/334455/.../QQKKAA
##                      钢板 AAA222/222333/333444/.../KKKAAA
const STRAIGHT_SEQS := [[1, 2, 3, 4, 5], [2, 3, 4, 5, 6], [3, 4, 5, 6, 7], [4, 5, 6, 7, 8],
	[5, 6, 7, 8, 9], [6, 7, 8, 9, 10], [7, 8, 9, 10, 11], [8, 9, 10, 11, 12],
	[9, 10, 11, 12, 13], [10, 11, 12, 13, 14]]
const TRIPLE_PAIR_SEQS := [[1, 2, 3], [2, 3, 4], [3, 4, 5], [4, 5, 6], [5, 6, 7], [6, 7, 8],
	[7, 8, 9], [8, 9, 10], [9, 10, 11], [10, 11, 12], [11, 12, 13], [12, 13, 14]]
const STEEL_SEQS := [[1, 2], [2, 3], [3, 4], [4, 5], [5, 6], [6, 7], [7, 8], [8, 9],
	[9, 10], [10, 11], [11, 12], [12, 13], [13, 14]]

var level: int = 2  # 当前级牌 2..14
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()


static func rank_of(card_id: int) -> int:
	var low := card_id & 1023
	if low == SMALL_JOKER:
		return 15
	if low == BIG_JOKER:
		return 16
	return card_id & 127


static func suit_of(card_id: int) -> int:
	if is_joker(card_id):
		return -1
	return (card_id >> 7) & 3


static func make_card(suit: int, rank: int, copy: int = 0) -> int:
	return (copy << 10) | (suit << 7) | rank


static func is_joker(card_id: int) -> bool:
	return (card_id & 1023) >= SMALL_JOKER


## 红桃级牌：无百搭，仅用于进贡惯例排除（红桃级牌通常不进贡）
static func is_heart_level(card_id: int, lv: int) -> bool:
	return not is_joker(card_id) and suit_of(card_id) == 1 and rank_of(card_id) == lv


## 牌点强度：大王 22 > 小王 21 > 级牌 20 > A 14 > K 13 > ... > 2
static func power_of(rank: int, lv: int) -> int:
	if rank == 16:
		return POWER_BIG_JOKER
	if rank == 15:
		return POWER_SMALL_JOKER
	if rank == lv:
		return POWER_LEVEL
	return rank


static func _seq_rank(v: int) -> int:
	return 14 if v == 1 else v


## 卡牌在 cards.png 图集中的格子索引（忽略 copy，两副牌共用同一像素牌面）
static func atlas_index(card_id: int) -> int:
	var r := rank_of(card_id)
	if r == 15:
		return 52  # 小王
	if r == 16:
		return 53  # 大王
	return (r - 2) * 4 + suit_of(card_id)


static func card_key(card_id: int) -> String:
	if card_id == SMALL_JOKER:
		return "JOKER_SMALL"
	if card_id == BIG_JOKER:
		return "JOKER_BIG"
	return "%s%s" % [RANK_CHARS[rank_of(card_id)], SUIT_CHARS[suit_of(card_id)]]


static func is_bomb(t: int) -> bool:
	return t == Type.BOMB or t == Type.FLUSH_STRAIGHT or t == Type.JOKER_BOMB


static func type_name(t: int) -> String:
	match t:
		Type.SINGLE: return "单张"
		Type.PAIR: return "对子"
		Type.TRIPLE: return "三同张"
		Type.FULL_HOUSE: return "三带对"
		Type.DOUBLE_TRIPLE: return "三连对"
		Type.STEEL_PLATE: return "钢板"
		Type.STRAIGHT: return "顺子"
		Type.BOMB: return "炸弹"
		Type.FLUSH_STRAIGHT: return "同花顺"
		Type.JOKER_BOMB: return "四大天王"
		_: return "无"


## 构造两副牌 108 张
func build_deck() -> Array[int]:
	var deck: Array[int] = []
	for copy in range(2):
		for s in range(4):
			for r in range(2, 15):
				deck.append(make_card(s, r, copy))
		deck.append((copy << 10) | SMALL_JOKER)
		deck.append((copy << 10) | BIG_JOKER)
	return deck


func shuffle_deck(seed: int = 0) -> Array[int]:
	var deck := build_deck()
	if seed != 0:
		rng.seed = seed
	for i in range(deck.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := deck[i]
		deck[i] = deck[j]
		deck[j] = tmp
	return deck


## 发牌并随机翻出一张牌，返回抓到该牌的座位作为首出者
func deal_with_flip(seed: int = 0) -> Dictionary:
	var hands: Array = deal(seed)
	var seat: int = rng.randi_range(0, 3)
	var flip_card: int = int(hands[seat][rng.randi_range(0, hands[seat].size() - 1)])
	return {"hands": hands, "flip_card": flip_card, "starter": seat}


func deal(seed: int = 0) -> Array:
	var deck := shuffle_deck(seed)
	var hands: Array = [[], [], [], []]
	for i in range(deck.size()):
		hands[i % 4].append(deck[i])
	for h in hands:
		h.sort_custom(_cmp_card)
	return hands


static func _cmp_card(a: int, b: int) -> bool:
	var ra := rank_of(a)
	var rb := rank_of(b)
	if ra != rb:
		return ra < rb
	return a < b


## 强度向量（严格对应规则大小链）：
##   四大天王 [3,...] > 6+张炸弹 [2,张数,点数] > 5张同花顺 [1,5,1,点数]
##   > 5张炸弹 [1,5,0,点数] > 4张炸弹 [1,4,0,点数] > 普通 [0,强度]
static func get_power(p: Dictionary) -> Array[int]:
	var t: int = int(p["type"])
	var rank_power: int = int(p.get("main_power", power_of(int(p["main_rank"]), 2)))
	match t:
		Type.JOKER_BOMB:
			return [3, 4, POWER_BIG_JOKER]
		Type.BOMB:
			var n := int(p["length"])
			if n >= 6:
				return [2, n, rank_power]
			return [1, n, 0, rank_power]
		Type.FLUSH_STRAIGHT:
			return [1, 5, 1, rank_power]
		_:
			return [0, rank_power]


static func _cmp_power(a: Array[int], b: Array[int]) -> int:
	var n := mini(a.size(), b.size())
	for i in range(n):
		if a[i] > b[i]:
			return 1
		if a[i] < b[i]:
			return -1
	return 0


## a 能否压过 b（b 为空表示自由出牌）
static func beats(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or int(a.get("type", Type.NONE)) == Type.NONE:
		return false
	if b.is_empty() or int(b.get("type", Type.NONE)) == Type.NONE:
		return true
	var ta: int = int(a["type"])
	var tb: int = int(b["type"])
	if is_bomb(ta) and not is_bomb(tb):
		return true
	if not is_bomb(ta) and is_bomb(tb):
		return false
	if is_bomb(ta):
		return _cmp_power(get_power(a), get_power(b)) > 0
	# 7 种普通牌型：仅同型同长度比主牌点强度（级牌 > A > ... > 2）
	return ta == tb and int(a["length"]) == int(b["length"]) and \
		int(a.get("main_power", 0)) > int(b.get("main_power", 0))


## 解析一组牌的所有合法解释（无百搭，精确匹配）
## 每项含 type / main_rank / main_power / length / cards / suit
func analyze(cards: Array, lv: int = -1) -> Array[Dictionary]:
	if lv < 0:
		lv = level
	if cards.is_empty():
		return []
	var wanted: Array[int] = []
	for c in cards:
		wanted.append(int(c))
	wanted.sort_custom(_cmp_card)
	var by_rank: Dictionary = {}
	for c in wanted:
		var r := rank_of(c)
		if not by_rank.has(r):
			by_rank[r] = []
		by_rank[r].append(c)

	var results: Array[Dictionary] = []
	var seen: Dictionary = {}
	var add_candidate := func(t: int, main_rank: int, length: int, picked: Array, suit: int = -1) -> void:
		if picked.is_empty() or picked.size() != wanted.size():
			return
		var ps: Array = picked.duplicate()
		ps.sort_custom(_cmp_card)
		if ps != wanted:
			return
		var key := "%d_%d_%d_%d" % [t, main_rank, length, suit]
		if seen.has(key):
			return
		seen[key] = true
		results.append({
			"type": t,
			"main_rank": main_rank,
			"main_power": power_of(main_rank, lv),
			"length": ps.size(),
			"cards": ps,
			"suit": suit,
		})

	# --- 单张 ---
	for c in wanted:
		add_candidate.call(Type.SINGLE, rank_of(c), 1, [c], suit_of(c))

	# --- 对子 / 三同 / 炸弹（4~10 张同点）---
	for r in range(2, 15):
		var pool: Array = by_rank.get(r, [])
		var cnt: int = pool.size()
		if cnt == 2:
			add_candidate.call(Type.PAIR, r, 2, pool, -1)
		elif cnt == 3:
			add_candidate.call(Type.TRIPLE, r, 3, pool, -1)
		elif cnt >= 4 and cnt <= 10:
			add_candidate.call(Type.BOMB, r, cnt, pool, -1)

	# --- 三带对（666+77，主点数为三张点数）---
	for tr in range(2, 15):
		var tpool: Array = by_rank.get(tr, [])
		if tpool.size() != 3:
			continue
		for pr in range(2, 15):
			if pr == tr:
				continue
			var ppool: Array = by_rank.get(pr, [])
			if ppool.size() != 2:
				continue
			var pick: Array = []
			pick.append_array(tpool)
			pick.append_array(ppool)
			add_candidate.call(Type.FULL_HOUSE, tr, 5, pick, -1)

	# --- 三连对（3 个连续对子，A 可作最小）---
	for seq in TRIPLE_PAIR_SEQS:
		var pick: Array = []
		var ok := true
		for v in seq:
			var pool: Array = by_rank.get(_seq_rank(v), [])
			if pool.size() != 2:
				ok = false
				break
			pick.append_array(pool)
		if ok:
			add_candidate.call(Type.DOUBLE_TRIPLE, seq[-1], 6, pick, -1)

	# --- 顺子（恰好 5 张，A 可作最小）---
	for seq in STRAIGHT_SEQS:
		var pick: Array = []
		var ok := true
		for v in seq:
			var pool: Array = by_rank.get(_seq_rank(v), [])
			if pool.is_empty():
				ok = false
				break
			pick.append(pool[0])
		if ok:
			add_candidate.call(Type.STRAIGHT, seq[-1], 5, pick, -1)

	# --- 同花顺（恰好 5 张同花色，A 可作最小）---
	for s in range(4):
		for seq in STRAIGHT_SEQS:
			var pick: Array = []
			var ok := true
			for v in seq:
				var found := -1
				for c in by_rank.get(_seq_rank(v), []):
					if suit_of(c) == s:
						found = c
						break
				if found < 0:
					ok = false
					break
				pick.append(found)
			if ok:
				add_candidate.call(Type.FLUSH_STRAIGHT, seq[-1], 5, pick, s)

	# --- 钢板（两组连续三张，A 可作最小）---
	for seq in STEEL_SEQS:
		var pick: Array = []
		var ok := true
		for v in seq:
			var pool: Array = by_rank.get(_seq_rank(v), [])
			if pool.size() != 3:
				ok = false
				break
			pick.append_array(pool)
		if ok:
			add_candidate.call(Type.STEEL_PLATE, seq[-1], 6, pick, -1)

	# --- 四大天王（两副牌的 4 张王）---
	var sj: Array = by_rank.get(15, [])
	var bj: Array = by_rank.get(16, [])
	if sj.size() == 2 and bj.size() == 2:
		add_candidate.call(Type.JOKER_BOMB, 16, 4, [sj[0], sj[1], bj[0], bj[1]], -1)

	return results


## 校验并挑选能压过 last 的最强解释；空字典表示不合法/压不过
func validate_play(cards: Array, last: Dictionary, lv: int = -1) -> Dictionary:
	var best: Dictionary = {}
	var best_power: Array[int] = []
	for p in analyze(cards, lv):
		if beats(p, last):
			var pw := get_power(p)
			if best.is_empty() or _cmp_power(pw, best_power) > 0:
				best = p
				best_power = pw
	return best


## 牌型中文摘要
static func describe(p: Dictionary) -> String:
	if p.is_empty():
		return "不出"
	var t: int = int(p["type"])
	var n := type_name(t)
	var r := int(p["main_rank"])
	if t == Type.SINGLE:
		if r == 15:
			return "小王"
		if r == 16:
			return "大王"
		return RANK_CHARS[r] + " 单张"
	if t == Type.STRAIGHT or t == Type.FLUSH_STRAIGHT or t == Type.STEEL_PLATE or t == Type.DOUBLE_TRIPLE:
		return "%s · %s" % [n, RANK_CHARS[clampi(r, 2, 14)]]
	if t == Type.BOMB:
		return "%d张%s · %s" % [int(p["length"]), n, RANK_CHARS[clampi(r, 2, 14)]]
	return "%s · %s" % [n, RANK_CHARS[clampi(r, 2, 14)]]
