extends Node
## 掼蛋 AI 决策器（组合优于继承：纯算法节点，由服务器/主机调用）
## 无百搭版；支持三种性格：steady 稳健 / aggressive 激进 / bomber 炸弹狂

const T = GuandanRules.Type

var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()


## 返回 {"cards": Array[int], "interp": Dictionary}；cards 为空表示不出（pass）
func decide(hand: Array, last: Dictionary, ctx: Dictionary) -> Dictionary:
	var level: int = int(ctx.get("level", 2))
	var seat: int = int(ctx.get("seat", -1))
	var style: String = str(ctx.get("style", "steady"))
	var counts: Array = ctx.get("hands_count", [27, 27, 27, 27])
	var last_owner: int = int(ctx.get("last_owner", -1))
	var is_teammate_lead := last_owner >= 0 and (seat % 2 == last_owner % 2)
	var opp_min := 99
	for i in range(4):
		if seat >= 0 and i % 2 != seat % 2 and not bool(ctx.get("finished", [false, false, false, false])[i]):
			opp_min = mini(opp_min, int(counts[i]))

	var candidates := build_candidates(hand, level, int(last.get("type", T.NONE)), int(last.get("length", -1)))
	var best: Dictionary = {}
	var best_score := 1e9

	for cand in candidates:
		var interp := Rules.validate_play(cand, last, level)
		if interp.is_empty():
			continue
		var score := _score(cand, interp, hand, level, last, is_teammate_lead, opp_min, style, ctx)
		if score < best_score:
			best_score = score
			best = {"cards": cand.duplicate(), "interp": interp}

	if best.is_empty():
		return {"cards": [], "interp": {}}

	# 队友出牌且非一手走完时，尽量不压队友（让队友保住先手）
	if is_teammate_lead and not last.is_empty():
		if best["cards"].size() != hand.size():
			return {"cards": [], "interp": {}}

	return best


## 生成结构化候选牌组（不枚举 2^27 子集）
func build_candidates(hand: Array, level: int, want_type: int = T.NONE, want_len: int = -1) -> Array:
	var by_rank: Dictionary = {}
	for raw in hand:
		var c := int(raw)
		var r := Rules.rank_of(c)
		if not by_rank.has(r):
			by_rank[r] = []
		by_rank[r].append(c)

	var out: Array = []
	var seen: Dictionary = {}
	var add := func(cards: Array) -> void:
		var s := cards.duplicate()
		s.sort()
		var k := str(s)
		if not seen.has(k):
			seen[k] = true
			out.append(s)

	# 炸弹长度不固定，压炸弹时应允许所有更大的张数
	var pass_filter := func(t: int, length: int) -> bool:
		if want_type == T.NONE:
			return true
		if t == T.BOMB and want_type == T.BOMB:
			return true
		return want_type == t and (want_len < 0 or want_len == length)

	# 单张（每个 rank 取最小一张）
	if pass_filter.call(T.SINGLE, 1):
		for r in range(2, 17):
			var pool: Array = by_rank.get(r, [])
			if pool.size() >= 1:
				add.call([pool[0]])

	# 同点组：对子 / 三同 / 炸弹（无百搭，必须精确张数）
	for r in range(2, 15):
		var pool: Array = by_rank.get(r, [])
		var cnt: int = pool.size()
		if cnt >= 2 and pass_filter.call(T.PAIR, 2):
			add.call([pool[0], pool[1]])
		if cnt >= 3 and pass_filter.call(T.TRIPLE, 3):
			add.call([pool[0], pool[1], pool[2]])
		if cnt >= 4 and pass_filter.call(T.BOMB, cnt):
			for n in range(4, cnt + 1):
				add.call(pool.slice(0, n))

	# 三带对
	if pass_filter.call(T.FULL_HOUSE, 5):
		for tr in range(2, 15):
			var tp: Array = by_rank.get(tr, [])
			if tp.size() < 3:
				continue
			for pr in range(2, 15):
				if pr == tr:
					continue
				var pp: Array = by_rank.get(pr, [])
				if pp.size() < 2:
					continue
				add.call([tp[0], tp[1], tp[2], pp[0], pp[1]])

	# 三连对（A 可作最小）
	if pass_filter.call(T.DOUBLE_TRIPLE, 6):
		for seq in GuandanRules.TRIPLE_PAIR_SEQS:
			var pick: Array = []
			var ok := true
			for v in seq:
				var pool: Array = by_rank.get(GuandanRules._seq_rank(v), [])
				if pool.size() < 2:
					ok = false
					break
				pick.append(pool[0])
				pick.append(pool[1])
			if ok:
				add.call(pick)

	# 顺子（恰好 5 张，A 可作最小）
	if pass_filter.call(T.STRAIGHT, 5):
		for seq in GuandanRules.STRAIGHT_SEQS:
			var pick: Array = []
			var ok := true
			for v in seq:
				var pool: Array = by_rank.get(GuandanRules._seq_rank(v), [])
				if pool.is_empty():
					ok = false
					break
				pick.append(pool[0])
			if ok:
				add.call(pick)

	# 同花顺（恰好 5 张同花色，A 可作最小）
	if pass_filter.call(T.FLUSH_STRAIGHT, 5):
		for s in range(4):
			for seq in GuandanRules.STRAIGHT_SEQS:
				var pick: Array = []
				var ok := true
				for v in seq:
					var found := -1
					for c in by_rank.get(GuandanRules._seq_rank(v), []):
						if Rules.suit_of(c) == s:
							found = c
							break
					if found < 0:
						ok = false
						break
					pick.append(found)
				if ok:
					add.call(pick)

	# 钢板（两组连续三张，A 可作最小）
	if pass_filter.call(T.STEEL_PLATE, 6):
		for seq in GuandanRules.STEEL_SEQS:
			var pick: Array = []
			var ok := true
			for v in seq:
				var pool: Array = by_rank.get(GuandanRules._seq_rank(v), [])
				if pool.size() < 3:
					ok = false
					break
				pick.append(pool[0])
				pick.append(pool[1])
				pick.append(pool[2])
			if ok:
				add.call(pick)

	# 四大天王
	if want_type == T.NONE or want_type == T.JOKER_BOMB:
		var sj: Array = by_rank.get(15, [])
		var bj: Array = by_rank.get(16, [])
		if sj.size() == 2 and bj.size() == 2:
			add.call([sj[0], sj[1], bj[0], bj[1]])

	return out


func _score(cand: Array, interp: Dictionary, hand: Array, level: int,
		last: Dictionary, teammate_lead: bool, opp_min: int, style: String, ctx: Dictionary) -> float:
	var t: int = int(interp["type"])
	var n := cand.size()
	var score := 0.0
	var is_bomb := Rules.is_bomb(t)

	# 一手走完：最高优先级
	if n == hand.size():
		return -1000.0

	# 基础出牌张数越多越好（减少回合）
	score -= n * 7.0

	# 拆牌惩罚
	var rank_groups := _group_by_rank(cand)
	for r in rank_groups.keys():
		var used: int = int(rank_groups[r])
		var hold: int = _count_rank(hand, int(r))
		if hold > used and used >= 2 and not is_bomb:
			score += 12.0 * used  # 拆对子/三同/炸弹

	# 大牌保留惩罚（级牌、2、王、A）
	for c in cand:
		var r := Rules.rank_of(int(c))
		if r == 16:
			score += 26.0
		elif r == 15:
			score += 20.0
		elif r == level:
			score += 5.0  # 级牌较珍贵
		elif r == 14:
			score += 6.0

	# 炸弹/同花顺使用成本（张数越大越舍不得）
	if is_bomb:
		var bomb_cost := 95.0
		if t == GuandanRules.Type.JOKER_BOMB:
			bomb_cost = 260.0
		elif t == GuandanRules.Type.FLUSH_STRAIGHT:
			bomb_cost = 120.0
		elif n >= 5:
			bomb_cost = 95.0 + 35.0 * (n - 4)
		if opp_min <= 2:
			bomb_cost *= 0.25  # 对手要跑了，果断炸
		elif opp_min <= 5:
			bomb_cost *= 0.55
		match style:
			"bomber":
				bomb_cost *= 0.55
			"aggressive":
				bomb_cost *= 0.8
			"steady":
				bomb_cost *= 1.15
		score += bomb_cost
	else:
		# 主动出牌时，偏好组合牌型而非零散单张
		if last.is_empty():
			match t:
				GuandanRules.Type.SINGLE:
					score += 18.0
				GuandanRules.Type.PAIR:
					score += 8.0
				GuandanRules.Type.TRIPLE, GuandanRules.Type.FULL_HOUSE:
					score -= 4.0
				GuandanRules.Type.STRAIGHT, GuandanRules.Type.STEEL_PLATE, GuandanRules.Type.DOUBLE_TRIPLE:
					score -= 14.0

	# 压制刚出完的队友：几乎不压（除非一手走完，上面已 return）
	if teammate_lead:
		score += 200.0

	# 对手快跑完时积极压制
	if opp_min <= 3 and not last.is_empty():
		score -= 30.0

	# 性格微调
	match style:
		"aggressive":
			score -= 6.0
		"bomber":
			score -= 10.0

	# 轻微随机扰动，避免每局 AI 完全一致
	score += rng.randf_range(-2.5, 2.5)
	return score


func _group_by_rank(cards: Array) -> Dictionary:
	var d: Dictionary = {}
	for c in cards:
		var r := Rules.rank_of(int(c))
		d[r] = int(d.get(r, 0)) + 1
	return d


func _count_rank(hand: Array, r: int) -> int:
	var n := 0
	for c in hand:
		if Rules.rank_of(int(c)) == r:
			n += 1
	return n
