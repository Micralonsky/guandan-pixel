extends Node
## 规则与流程自检（命令行：godot --headless --path . -- --verify）

const ResultOverlayScript := preload("res://scripts/result_overlay.gd")

var ok := 0
var fail := 0


func chk(cond: bool, name: String) -> void:
	if cond:
		ok += 1
	else:
		fail += 1
		print("[VERIFY] FAIL: ", name)


func _ready() -> void:
	var c := func(s: int, r: int, copy: int = 0) -> int:
		return GuandanRules.make_card(s, r, copy)
	var h7: int = c.call(1, 7)

	# 牌组
	var deck := Rules.build_deck()
	chk(deck.size() == 108, "108 cards")
	var ids := {}
	for card in deck:
		ids[int(card)] = true
	chk(ids.size() == 108, "unique card ids")

	# 无百搭
	chk(Rules.analyze([h7, c.call(0, 3), c.call(0, 4), c.call(0, 6), c.call(0, 7)], 7).is_empty(),
		"no wild: heart7 cannot act as 5")
	chk(Rules.analyze([h7, c.call(0, 3), c.call(0, 4), c.call(0, 5), c.call(0, 6)], 7).any(
		func(p): return int(p["type"]) == GuandanRules.Type.STRAIGHT), "heart7 is natural 7")
	chk(Rules.analyze([h7, c.call(0, 7), c.call(2, 7), c.call(3, 7)], 7).any(
		func(p): return int(p["type"]) == GuandanRules.Type.BOMB), "heart7 forms bomb")
	chk(Rules.analyze([c.call(1, 10), c.call(0, 4), c.call(0, 5), c.call(0, 6), c.call(0, 8)], 2).is_empty(),
		"no wild: heart10 cannot act as 7")

	# 级牌大小链
	chk(GuandanRules.power_of(16, 7) > GuandanRules.power_of(15, 7), "big joker > small joker")
	chk(GuandanRules.power_of(15, 7) > GuandanRules.power_of(7, 7), "small joker > level")
	chk(GuandanRules.power_of(7, 7) > GuandanRules.power_of(14, 7), "level > A")
	var p7: Dictionary = Rules.analyze([h7], 7)[0]
	var pA: Dictionary = Rules.analyze([c.call(0, 14)], 7)[0]
	chk(GuandanRules.beats(p7, pA), "level7 single beats A")
	chk(not GuandanRules.beats(pA, p7), "A cannot beat level7")

	# 十种牌型（含 A 作最小牌）
	chk(Rules.analyze([c.call(0, 7)], 7).any(func(p): return int(p["type"]) == GuandanRules.Type.SINGLE), "single")
	chk(Rules.analyze([c.call(0, 8), c.call(1, 8)], 7).any(func(p): return int(p["type"]) == GuandanRules.Type.PAIR), "pair")
	chk(Rules.analyze([c.call(0, 9), c.call(1, 9), c.call(2, 9)], 7).any(func(p): return int(p["type"]) == GuandanRules.Type.TRIPLE), "triple")
	chk(Rules.analyze([c.call(0, 9), c.call(1, 9), c.call(2, 9), c.call(0, 5), c.call(1, 5)], 7).any(
		func(p): return int(p["type"]) == GuandanRules.Type.FULL_HOUSE), "full house")
	chk(Rules.analyze([c.call(0, 14), c.call(1, 14), c.call(0, 2), c.call(1, 2), c.call(0, 3), c.call(1, 3)], 7).any(
		func(p): return int(p["type"]) == GuandanRules.Type.DOUBLE_TRIPLE), "AA2233")
	chk(Rules.analyze([c.call(0, 14), c.call(0, 2), c.call(0, 3), c.call(0, 4), c.call(0, 5)], 7).any(
		func(p): return int(p["type"]) == GuandanRules.Type.STRAIGHT), "A2345")
	chk(Rules.analyze([c.call(0, 10), c.call(0, 11), c.call(0, 12), c.call(0, 13), c.call(0, 14)], 7).any(
		func(p): return int(p["type"]) == GuandanRules.Type.STRAIGHT), "10JQKA")
	chk(Rules.analyze([c.call(0, 14), c.call(1, 14), c.call(2, 14), c.call(0, 2), c.call(1, 2), c.call(2, 2)], 7).any(
		func(p): return int(p["type"]) == GuandanRules.Type.STEEL_PLATE), "AAA222")
	# 连续牌型必须覆盖以 2 开头的全部序列（BUG 回归：222333 / 23456 无法出牌）
	chk(Rules.analyze([c.call(0, 2), c.call(0, 3), c.call(0, 4), c.call(0, 5), c.call(0, 6)], 7).any(
		func(p): return int(p["type"]) == GuandanRules.Type.STRAIGHT), "23456 is a valid straight")
	chk(Rules.analyze([c.call(0, 2), c.call(1, 2), c.call(0, 3), c.call(1, 3), c.call(0, 4), c.call(1, 4)], 7).any(
		func(p): return int(p["type"]) == GuandanRules.Type.DOUBLE_TRIPLE), "223344 is a valid triple pair")
	chk(Rules.analyze([c.call(0, 2), c.call(1, 2), c.call(2, 2), c.call(0, 3), c.call(1, 3), c.call(2, 3)], 7).any(
		func(p): return int(p["type"]) == GuandanRules.Type.STEEL_PLATE), "222333 is a valid steel plate")
	for st in range(2, 11):
		var sq: Array = []
		for k in range(5):
			sq.append(c.call(0, st + k))
		chk(Rules.analyze(sq, 7).any(
			func(p): return int(p["type"]) == GuandanRules.Type.STRAIGHT), "straight start %d" % st)
	for st in range(2, 14):
		var sq2: Array = []
		for k in range(2):
			sq2.append(c.call(0, st + k))
			sq2.append(c.call(1, st + k))
			sq2.append(c.call(2, st + k))
		chk(Rules.analyze(sq2, 7).any(
			func(p): return int(p["type"]) == GuandanRules.Type.STEEL_PLATE), "steel start %d" % st)
	for st in range(2, 13):
		var sq3: Array = []
		for k in range(3):
			sq3.append(c.call(0, st + k))
			sq3.append(c.call(1, st + k))
		chk(Rules.analyze(sq3, 7).any(
			func(p): return int(p["type"]) == GuandanRules.Type.DOUBLE_TRIPLE), "triple pair start %d" % st)
	chk(Rules.analyze([c.call(0, 7), c.call(1, 7), c.call(2, 7), c.call(3, 7)], 7).any(
		func(p): return int(p["type"]) == GuandanRules.Type.BOMB), "4-card bomb")

	# 大小链
	var fs_d: Dictionary = {}
	for p in Rules.analyze([c.call(0, 3), c.call(0, 4), c.call(0, 5), c.call(0, 6), c.call(0, 7)], 7):
		if int(p["type"]) == GuandanRules.Type.FLUSH_STRAIGHT:
			fs_d = p
	var b5: Dictionary = Rules.analyze([c.call(0, 5), c.call(1, 5), c.call(2, 5), c.call(3, 5), c.call(0, 5, 1)], 7)[0]
	var b6: Dictionary = Rules.analyze([c.call(0, 7), c.call(1, 7), c.call(2, 7), c.call(3, 7), c.call(0, 7, 1), c.call(1, 7, 1)], 7)[0]
	var jb: Dictionary = Rules.analyze([(0 << 10) | 512, (1 << 10) | 512, (0 << 10) | 513, (1 << 10) | 513], 7)[0]
	chk(not fs_d.is_empty(), "flush straight")
	chk(GuandanRules.beats(fs_d, b5), "flush > 5-card bomb")
	chk(GuandanRules.beats(b6, fs_d), "6-card bomb > flush")
	chk(GuandanRules.beats(jb, b6), "four jokers > 6-card bomb")
	chk(GuandanRules.beats(b5, Rules.analyze([c.call(0, 7), c.call(1, 7), c.call(2, 7), c.call(3, 7)], 7)[0]),
		"5-card bomb > 4-card bomb")

	# 过 A 条件与接风
	GameState.level = 14
	GameState.finish_order = [0, 2, 1]  # 头游 0、二游 2 同队 = 双下
	GameState._finish_round()
	chk(bool(GameState.round_result["passed_a"]), "A level: double-down wins")
	GameState.level = 14
	GameState.finish_order = [0, 1, 2]  # 头游 0、三游 2 同队 = 单下，不过 A
	GameState._finish_round()
	chk(not bool(GameState.round_result["passed_a"]) and GameState.level == 14, "A level: non-double-down stays")
	GameState.phase = "playing"
	GameState.finish_order = [0, 2, 3]  # 三游 3 走完，搭档 1 未走完
	GameState.last_owner = 3
	GameState.current_turn = 1
	chk(GameState._next_leader_after_all_pass() == 1, "third place finish: partner borrows wind")

	# 抗贡识别第二副大王（三游/末游单下时末游 3 持有两副牌的大王）
	GameState.level = 2
	GameState.hands = [[], [], [], []]
	GameState.hands[0] = [c.call(0, 3)]
	GameState.hands[1] = [c.call(0, 3, 1)]
	GameState.hands[2] = [c.call(0, 4)]
	GameState.hands[3] = [(0 << 10) | 513, (1 << 10) | 513, c.call(0, 5)]
	GameState.last_round_result = {"finish_order": [0, 1, 2, 3]}
	GameState._setup_tributes()
	chk(GameState._tribute_starter == 0 and GameState.pending_tributes.is_empty(),
		"resist tribute recognizes 2nd-copy big joker")

	# 出牌从小到大排序 + 结算进贡提示
	GameState.level = 2
	GameState.phase = "playing"
	GameState.hands = [[], [], [], []]
	var messy := [c.call(0, 7), c.call(0, 3), c.call(1, 7), c.call(1, 3), c.call(2, 7)]
	GameState.hands[0] = messy.duplicate()
	GameState.current_turn = 0
	GameState.last_play = {}
	chk(GameState.apply_play(0, messy), "apply_play succeeds with unsorted input")
	var rec: Array = GameState.last_play["cards"]
	chk(rec.size() == 5 and int(rec[0]) == c.call(0, 3) and int(rec[4]) == c.call(2, 7),
		"played cards sorted ascending")
	var hint: Array = ResultOverlayScript._build_tribute_lines([0, 2, 1, 3], [
		{"name": "你"}, {"name": "阿花"}, {"name": "老K"}, {"name": "小柚"}])
	chk(hint.size() == 4 and str(hint[0]).begins_with("小柚 → 你") and str(hint[1]).begins_with("阿花 → 老K"),
		"double-down tribute hint")

	# 一对玩家（同队两人）出完立即结束，并登记未打出的牌
	GameState.level = 2
	GameState.phase = "playing"
	GameState.finish_order.clear()
	GameState.hands = [[c.call(0, 3)], [c.call(0, 4), c.call(0, 5)],
		[c.call(0, 6)], [c.call(0, 7), c.call(0, 8), c.call(0, 9)]]
	GameState.current_turn = 0
	GameState.last_play = {}
	chk(GameState.apply_play(0, [c.call(0, 3)]), "first player finishes")
	chk(GameState.phase == "playing" and GameState.finish_order == [0], "round continues before pair done")
	chk(GameState.apply_pass(1), "seat 1 passes")
	chk(GameState.apply_play(2, [c.call(0, 6)]), "partner finishes -> pair done")
	chk(GameState.phase == "round_end", "round ends immediately when a pair finishes")
	var rr: Dictionary = GameState.round_result
	chk((rr["finish_order"] as Array) == [0, 2, 1, 3], "remaining ranks by fewest cards")
	chk(int(rr["levels_gained"]) == 3 and bool(rr["passed_a"]) == false, "pair finish at 2 -> +3 levels")
	var rem: Array = rr["remaining"]
	chk(rem.size() == 4 and (rem[0] as Array).is_empty() and (rem[2] as Array).is_empty()
		and (rem[1] as Array).size() == 2 and (rem[3] as Array).size() == 3,
		"result carries unplayed cards")
	var ov: Control = ResultOverlayScript.new()
	ov.show_result(rr, [{"name": "你"}, {"name": "阿花"}, {"name": "老K"}, {"name": "小柚"}],
		null, [], true, rem, null)
	chk(ov.visible and (ov.remaining_hands as Array).size() == 4, "overlay receives unplayed cards")
	ov.free()

	# AI 完整对局（3 个级牌档位）
	for lv in [2, 7, 14]:
		for game in range(6):
			var info: Dictionary = Rules.deal_with_flip(game * 137 + lv)
			var hs: Array = info["hands"]
			var hands_ai: Array = []
			for h in hs:
				hands_ai.append(h.duplicate())
			var last: Dictionary = {}
			var owner := -1
			var pass_run := 0
			var finished: Array = []
			var turns := 0
			var pair_done := (finished.has(0) and finished.has(2)) or (finished.has(1) and finished.has(3))
			while not pair_done and turns < 900:
				turns += 1
				var seat := -1
				for step in range(1, 5):
					var s := (owner + step) % 4
					if not finished.has(s):
						seat = s
						break
				if seat < 0:
					break
				var counts: Array = []
				var fin_flags: Array = []
				for k in range(4):
					counts.append(hands_ai[k].size())
					fin_flags.append(hands_ai[k].is_empty())
				var mv: Dictionary = AI.decide(hands_ai[seat], last, {
					"level": lv, "seat": seat, "style": "steady",
					"hands_count": counts, "finished": fin_flags, "last_owner": owner})
				var cards: Array = mv["cards"]
				if not cards.is_empty():
					var interp := Rules.validate_play(cards, last, lv)
					chk(not interp.is_empty(), "AI legal play lv=%d game=%d" % [lv, game])
					if interp.is_empty():
						break
					for card in cards:
						hands_ai[seat].erase(int(card))
					last = interp
					owner = seat
					pass_run = 0
					if hands_ai[seat].is_empty():
						finished.append(seat)
						pair_done = (finished.has(0) and finished.has(2)) or (finished.has(1) and finished.has(3))
				else:
					chk(not last.is_empty(), "AI pass only when last exists")
					if last.is_empty():
						break
					pass_run += 1
					var need := 0
					for k in range(4):
						if not finished.has(k) and k != owner:
							need += 1
					if pass_run >= need:
						last = {}
						owner = -1
						pass_run = 0
			chk(pair_done, "AI game finishes on pair done lv=%d game=%d turns=%d" % [lv, game, turns])

	print("[VERIFY] ok=%d fail=%d" % [ok, fail])
	get_tree().quit(1 if fail > 0 else 0)
