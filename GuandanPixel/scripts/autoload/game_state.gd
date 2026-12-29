extends Node
## 对局状态机（权威逻辑，与 UI / 网络解耦，通过信号驱动表现层）
## 逆时针出牌；任意一对玩家（同队两人）出完即结束本副牌并展示未打出的牌；
## 无百搭；接风；进贡还贡抗贡；报牌；打 A 需双下过 A。

signal match_started(config: Dictionary)
signal round_started(round_no: int, level: int)
signal flipped(starter: int, card: int)   ## 首局翻牌定首出者
signal dealt(hands: Array)
signal turn_changed(seat: int, last_play: Dictionary)
signal play_committed(seat: int, cards: Array, interp: Dictionary)
signal passed(seat: int)
signal reported(seat: int, remaining: int)   ## 报牌：出完一手后剩余 ≤10 张
signal borrow_wind(seat: int, from_seat: int) ## 借风出牌：头游/二游搭档承接领出权
signal tribute_phase(info: Dictionary)
signal round_finished(result: Dictionary)
signal match_won(winner_team: int, result: Dictionary)

var config: Dictionary = {}           # {mode, seats:[4], seed}
var seats: Array = []                 # 4 × {name, gender, is_ai, voice_id, style, avatar}
var hands: Array = [[], [], [], []]
var level: int = 2
var round_no: int = 1
var current_turn: int = 0
var last_play: Dictionary = {}        # {cards, interp, owner}
var last_owner: int = -1
var pass_count: int = 0
var finish_order: Array = []
var played_log: Dictionary = {}       # card_id -> count，供 AI 记牌
var phase: String = "idle"            # idle / tribute / playing / round_end / match_end
var tribute: Dictionary = {}          # {from, to, phase:"tribute"/"return", card}
var pending_tributes: Array = []
var _tribute_starter: int = -1   ## 进贡完成后首出者
var flip_card: int = -1          ## 首局翻出的牌
var round_result: Dictionary = {}
var last_round_result: Dictionary = {}
var total_levels: Array = [2, 2]
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()


func start_match(cfg: Dictionary) -> void:
	config = cfg.duplicate(true)
	seats = cfg.get("seats", []).duplicate(true)
	level = int(cfg.get("start_level", 2))
	round_no = 1
	total_levels = [level, level]
	match_started.emit(config)
	start_round()


func start_round(seed: int = 0) -> void:
	var flip_info: Dictionary = Rules.deal_with_flip(seed if seed != 0 else rng.randi())
	var dealt_hands: Array = flip_info["hands"]
	hands = [[], [], [], []]
	for i in range(4):
		hands[i] = dealt_hands[i].duplicate()
	flip_card = int(flip_info["flip_card"])
	played_log.clear()
	finish_order.clear()
	last_play = {}
	last_owner = -1
	pass_count = 0
	tribute = {}
	pending_tributes.clear()
	_tribute_starter = -1
	phase = "playing"
	# 逆时针出牌：(seat + 1) % 4 为下家（屏幕布局：下→右→上→左）
	# 首局翻牌定首出者；之后默认上局头游方先出（进贡时按进贡规则另定）
	var starter: int
	if last_round_result.is_empty() or not last_round_result.has("finish_order"):
		starter = int(flip_info["starter"])
		flipped.emit(starter, flip_card)
	else:
		starter = int(last_round_result["finish_order"][0])
	current_turn = starter
	round_started.emit(round_no, level)
	dealt.emit(hands)
	# 第 2 局起按上局结果触发进贡
	if round_no > 1 and not last_round_result.is_empty():
		_setup_tributes()
	if pending_tributes.is_empty() and tribute.is_empty():
		turn_changed.emit(current_turn, last_play)


## 根据上局名次构造进贡队列：单下 末游→头游；双下 末游→头游 且 三游→二游
## 抗贡：进贡方合计抓到两副牌中全部两张大王，则全部免贡，由头游方先出
## 先手：单下由进贡者先出；双下由进贡牌较大者先出；抗贡由头游先出
func _setup_tributes() -> void:
	var order: Array = last_round_result.get("finish_order", [])
	if order.size() < 4:
		return
	var pairs: Array = [[order[3], order[0]]]
	var double_down: bool = (int(order[2]) % 2 == int(order[3]) % 2)
	if double_down:
		pairs.append([order[2], order[1]])

	var givers: Array = []
	for pair in pairs:
		if not givers.has(int(pair[0])):
			givers.append(int(pair[0]))
	var big_jokers := 0
	for g in givers:
		for c in hands[int(g)]:
			if Rules.rank_of(int(c)) == 16:  # 两张大王（含第二副牌）
				big_jokers += 1
	if big_jokers >= 2:
		for g in givers:
			tribute_phase.emit({"from": g, "to": -1, "phase": "resist", "card": -1})
		_tribute_starter = int(order[0])
		current_turn = _tribute_starter
		return

	var max_given_rank := -1
	var starter_giver := -1
	for pair in pairs:
		var giver := int(pair[0])
		var receiver := int(pair[1])
		var card := _pick_tribute_card(giver)
		if card < 0:
			continue
		if Rules.rank_of(card) > max_given_rank:
			max_given_rank = Rules.rank_of(card)
			starter_giver = giver
		pending_tributes.append({"from": giver, "to": receiver, "phase": "tribute", "card": card})
	_tribute_starter = starter_giver
	_pending_tribute_next()


## 进贡牌：全手牌最大的一张；按惯例排除红桃级牌，大小王可以进贡
func _pick_tribute_card(seat: int) -> int:
	var best := -1
	for c in hands[seat]:
		if Rules.is_heart_level(int(c), level):
			continue
		if best < 0 or Rules.rank_of(int(c)) > Rules.rank_of(best):
			best = int(c)
	return best


func _pending_tribute_next() -> void:
	if pending_tributes.is_empty():
		tribute = {}
		phase = "playing"
		if _tribute_starter >= 0:
			current_turn = _tribute_starter
			_tribute_starter = -1
		turn_changed.emit(current_turn, last_play)
		return
	tribute = pending_tributes.pop_front()
	phase = "tribute"
	tribute_phase.emit(tribute.duplicate())
	# 进贡者若是 AI，立刻自动进贡
	if _is_ai(int(tribute["from"])):
		apply_tribute(int(tribute["from"]), int(tribute["card"]))


func _is_ai(seat: int) -> bool:
	if seat < 0 or seat >= seats.size():
		return false
	return bool(seats[seat].get("is_ai", false))


## 还贡牌：选一张 10 及以下的牌；无则选最小牌
func _pick_return_card(seat: int) -> int:
	var best := -1
	for c in hands[seat]:
		var r := Rules.rank_of(int(c))
		if r <= 10:
			if best < 0 or r < Rules.rank_of(best):
				best = int(c)
	if best < 0:
		for c in hands[seat]:
			if best < 0 or Rules.rank_of(int(c)) < Rules.rank_of(best):
				best = int(c)
	return best


func apply_tribute(seat: int, card: int) -> bool:
	if phase != "tribute" or tribute.is_empty() or int(tribute["from"]) != seat:
		return false
	if Rules.is_heart_level(card, level):
		return false  # 红心级牌按惯例不可进贡
	if not _remove_card(seat, card):
		return false
	var to := int(tribute["to"])
	hands[to].append(card)
	hands[to].sort_custom(Rules._cmp_card)
	tribute["phase"] = "return"
	tribute["given"] = card
	tribute_phase.emit(tribute.duplicate())
	if _is_ai(to):
		apply_return(to, _pick_return_card(to))
	return true


func apply_return(seat: int, card: int) -> bool:
	if phase != "tribute" or tribute.is_empty() or int(tribute["to"]) != seat:
		return false
	if card >= 0 and not _remove_card(seat, card):
		return false
	var from := int(tribute["from"])
	if card >= 0:
		hands[from].append(card)
		hands[from].sort_custom(Rules._cmp_card)
	tribute["returned"] = card
	tribute_phase.emit(tribute.duplicate())
	_pending_tribute_next()
	return true


func _remove_card(seat: int, card: int) -> bool:
	var idx: int = hands[seat].find(card)
	if idx < 0:
		return false
	hands[seat].remove_at(idx)
	return true


## 执行一次出牌；返回是否成功
func apply_play(seat: int, cards: Array) -> bool:
	if phase != "playing" or seat != current_turn:
		return false
	if cards.is_empty():
		return false
	# 打出的牌统一按点数从小到大排序（记录、同步与展示一致）
	var sorted_cards := cards.duplicate()
	sorted_cards.sort_custom(Rules._cmp_card)
	var interp := Rules.validate_play(sorted_cards, last_play, level)
	if interp.is_empty():
		return false
	for c in sorted_cards:
		_remove_card(seat, int(c))
		played_log[int(c)] = int(played_log.get(int(c), 0)) + 1
	last_play = {"cards": sorted_cards.duplicate(), "interp": interp, "owner": seat}
	last_owner = seat
	pass_count = 0
	play_committed.emit(seat, sorted_cards.duplicate(), interp)

	# 报牌：出完一手牌后剩余 10 张及以下必须报张数
	var rem: int = int(hands[seat].size())
	if rem > 0 and rem <= 10:
		reported.emit(seat, rem)

	if rem == 0:
		finish_order.append(seat)
		# 一对玩家（同队两人）出完，立即结束本局；否则保留 last_play 让余下各家继续压牌
		if pair_finished(finish_order):
			_finish_round()
			return true
	current_turn = _next_active(seat)
	turn_changed.emit(current_turn, last_play)
	return true


func apply_pass(seat: int) -> bool:
	if phase != "playing" or seat != current_turn:
		return false
	if last_play.is_empty():
		return false  # 自由出牌时不能过
	passed.emit(seat)
	pass_count += 1
	var need_pass := 0
	for s in range(4):
		if not finish_order.has(s) and s != last_owner:
			need_pass += 1
	if pass_count >= need_pass:
		# 全过：确定下一圈领出者（含头游/二游「借风出牌」）
		var next_lead := _next_leader_after_all_pass()
		last_play = {}
		last_owner = -1
		pass_count = 0
		current_turn = next_lead
	else:
		current_turn = _next_active(seat)
	turn_changed.emit(current_turn, last_play)
	return true


## 全过后领出权（接风 / 借风）：
## 1) 最后出牌者仍在本局 → 他自己领出下一圈；
## 2) 最后出牌者已出完最后一手且余下各家均不压 → 由其搭档接风领出；
## 3) 搭档也已走完 → 逆时针顺延给下一位未走完者。
func _next_leader_after_all_pass() -> int:
	if last_owner < 0:
		return _next_active(current_turn)
	if not finish_order.has(last_owner):
		return last_owner
	var partner := (last_owner + 2) % 4
	if not finish_order.has(partner):
		borrow_wind.emit(partner, last_owner)
		return partner
	return _next_active(last_owner)


## 逆时针下一位未走完的玩家
func _next_active(from_seat: int) -> int:
	for step in range(1, 5):
		var s := (from_seat + step) % 4
		if not finish_order.has(s):
			return s
	return from_seat


## 是否已有同队两人（0&2 或 1&3）全部出完
static func pair_finished(order: Array) -> bool:
	return (order.has(0) and order.has(2)) or (order.has(1) and order.has(3))


## 补全头游/二游/三游/末游名次：未走完者按剩余张数少者在前，张数相同按座次
func _complete_order() -> Array:
	var order := finish_order.duplicate()
	var rest: Array[int] = []
	for s in range(4):
		if not order.has(s):
			rest.append(s)
	rest.sort_custom(func(a: int, b: int) -> bool:
		var ca: int = hands[a].size()
		var cb: int = hands[b].size()
		if ca != cb:
			return ca < cb
		return a < b)
	for s in rest:
		order.append(s)
	return order


## 升级结算：
## 头游+二游（同队）升 3 级（2→5）；头游+三游 升 2 级（2→4）；头游+末游 升 1 级（2→3）。
## 只升头游所在队伍；从 2打到 A，打 A 时必须双下（头游+二游）才过 A 获胜，不能直接超过 A。
## round_result["remaining"] 附带四家未打出的手牌，供结算画面展示。
func _finish_round() -> void:
	phase = "round_end"
	var order := _complete_order()
	var winner_team := int(order[0]) % 2
	var partner_rank := 4  # 头游搭档的名次（2/3/4）
	for pos in range(1, 4):
		if int(order[pos]) % 2 == winner_team:
			partner_rank = pos + 1
			break
	var base_gain := 1
	if partner_rank == 2:
		base_gain = 3
	elif partner_rank == 3:
		base_gain = 2
	var old_level := level
	var passed_a := false
	if level >= 14:
		# 打 A 时仅双下可过 A，其余情况继续打 A
		passed_a = (partner_rank == 2)
	else:
		level = mini(14, level + base_gain)
	round_result = {
		"finish_order": order,
		"winner_team": winner_team,
		"partner_rank": partner_rank,
		"levels_gained": level - old_level,
		"base_gain": base_gain,
		"old_level": old_level,
		"new_level": level,
		"passed_a": passed_a,
		"round_no": round_no,
		"remaining": [hands[0].duplicate(), hands[1].duplicate(),
			hands[2].duplicate(), hands[3].duplicate()],
	}
	last_round_result = round_result.duplicate(true)
	round_finished.emit(round_result)
	if passed_a:
		phase = "match_end"
		match_won.emit(winner_team, round_result)
	else:
		round_no += 1
		# 稍作停顿后由外部调用 start_round()


func ai_take_turn(seat: int) -> void:
	if phase != "playing" or seat != current_turn:
		return
	var ctx := {
		"level": level,
		"seat": seat,
		"style": str(seats[seat].get("style", "steady")),
		"hands_count": [hands[0].size(), hands[1].size(), hands[2].size(), hands[3].size()],
		"finished": [finish_order.has(0), finish_order.has(1), finish_order.has(2), finish_order.has(3)],
		"last_owner": last_owner,
		"played": played_log,
	}
	var move := AI.decide(hands[seat], last_play, ctx)
	if move["cards"].is_empty():
		apply_pass(seat)
	else:
		apply_play(seat, move["cards"])


func snapshot() -> Dictionary:
	return {
		"phase": phase,
		"level": level,
		"round_no": round_no,
		"current_turn": current_turn,
		"last_play": last_play,
		"hands_count": [hands[0].size(), hands[1].size(), hands[2].size(), hands[3].size()],
		"finish_order": finish_order.duplicate(),
		"tribute": tribute.duplicate(),
	}
