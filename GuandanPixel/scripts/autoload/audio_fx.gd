extends Node
## Balatro 风格 Chiptune 音效发生器（AudioStreamGenerator 实时合成，零外部音频依赖）

const SR := 22050.0
var sfx_enabled: bool = true
var bgm_enabled: bool = false
var sfx_volume: float = 0.55

var _sfx_gen: AudioStreamGenerator
var _sfx_player: AudioStreamPlayer
var _sfx_buf: Array[float] = []
var _sfx_pos: int = 0

var _bgm_gen: AudioStreamGenerator
var _bgm_player: AudioStreamPlayer
var _bgm_buf: Array[float] = []
var _bgm_pos: int = 0
var _bgm_step: int = 0
var _bgm_accum: float = 0.0

const BGM_BASS := [110.0, 0, 110.0, 0, 146.83, 0, 130.81, 0,
					98.0, 0, 98.0, 0, 130.81, 0, 164.81, 0]
const BGM_LEAD := [440.0, 0, 0, 523.25, 0, 0, 659.25, 0,
					392.0, 0, 0, 523.25, 0, 659.25, 0, 0]


func _ready() -> void:
	_sfx_gen = AudioStreamGenerator.new()
	_sfx_gen.mix_rate = SR
	_sfx_gen.buffer_length = 0.25
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.stream = _sfx_gen
	add_child(_sfx_player)
	_sfx_player.play()

	_bgm_gen = AudioStreamGenerator.new()
	_bgm_gen.mix_rate = SR
	_bgm_gen.buffer_length = 0.25
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.stream = _bgm_gen
	_bgm_player.volume_db = -16.0
	add_child(_bgm_player)
	_bgm_player.play()


func _process(delta: float) -> void:
	var sfx_pb := _sfx_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if sfx_pb != null:
		_pump(sfx_pb, false)
	var bgm_pb := _bgm_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if bgm_pb != null:
		if bgm_enabled:
			_bgm_accum += delta
			var step_dur := 0.17
			while _bgm_accum >= step_dur:
				_bgm_accum -= step_dur
				_append_bgm_step()
		_pump(bgm_pb, true)


func _pump(pb: AudioStreamGeneratorPlayback, is_bgm: bool) -> void:
	var buf := _bgm_buf if is_bgm else _sfx_buf
	var avail := pb.get_frames_available()
	var n := mini(avail, buf.size() - ( _bgm_pos if is_bgm else _sfx_pos))
	var gain := 1.0 if is_bgm else sfx_volume
	for i in range(n):
		var idx := (_bgm_pos if is_bgm else _sfx_pos) + i
		var v: float = clampf(buf[idx] * gain, -0.95, 0.95)
		pb.push_frame(Vector2(v, v))
	if is_bgm:
		_bgm_pos += n
		if _bgm_pos > 8192 and _bgm_pos * 2 > _bgm_buf.size():
			_bgm_buf = _bgm_buf.slice(_bgm_pos)
			_bgm_pos = 0
	else:
		_sfx_pos += n
		if _sfx_pos > 8192 and _sfx_pos * 2 > _sfx_buf.size():
			_sfx_buf = _sfx_buf.slice(_sfx_pos)
			_sfx_pos = 0


func _append_bgm_step() -> void:
	var i := _bgm_step % 16
	_bgm_step += 1
	var bass: float = float(BGM_BASS[i])
	var lead: float = float(BGM_LEAD[i])
	var samples := int(SR * 0.17)
	for k in range(samples):
		var t := float(k) / SR
		var env := 1.0 - float(k) / float(samples)
		var v := 0.0
		if bass > 0.0:
			v += _square(t * bass) * 0.10 * env
		if lead > 0.0:
			v += _tri(t * lead) * 0.07 * env
		_bgm_buf.append(v)


func _square(phase: float) -> float:
	return 1.0 if fmod(phase, 1.0) < 0.5 else -1.0


func _tri(phase: float) -> float:
	var p := fmod(phase, 1.0)
	return 4.0 * absf(p - 0.5) - 1.0


func _noise() -> float:
	return randf() * 2.0 - 1.0


## 生成音效采样队列
func play(name: String, params: Dictionary = {}) -> void:
	if not sfx_enabled:
		return
	var s: Array[float] = []
	match name:
		"hover":
			s = _tone([1120.0], 0.025, "square", 0.18)
		"select":
			s = _tone([880.0], 0.045, "square", 0.30)
			s.append_array(_tone([1320.0], 0.035, "square", 0.20))
		"deal":
			s = _noise_burst(0.032, 0.22)
			s.append_array(_tone([660.0], 0.025, "square", 0.14))
		"play":
			s = _tone([523.25], 0.055, "square", 0.30)
			s.append_array(_tone([783.99], 0.09, "square", 0.28))
		"pass":
			s = _sweep(420.0, 200.0, 0.12, "tri", 0.26)
		"bomb":
			s = _sweep(190.0, 42.0, 0.42, "square", 0.42)
			var n := _noise_burst(0.38, 0.34)
			for i in range(n.size()):
				var t := float(i) / float(n.size())
				s[i] = clampf(s[i] + n[i] * (1.0 - t * 0.7), -1.0, 1.0)
			s.append_array(_arp([1046.5, 1318.5, 1567.98], 0.05, 0.22))
		"flush":
			s = _arp([523.25, 659.25, 783.99, 1046.5, 1318.5], 0.055, 0.30)
		"joker":
			s = _arp([523.25, 659.25, 783.99, 1046.5, 1318.5, 1567.98, 2093.0], 0.055, 0.34)
		"levelup":
			s = _arp([392.0, 523.25, 659.25, 783.99, 1046.5], 0.07, 0.30)
		"win":
			s = _arp([523.25, 659.25, 783.99, 1046.5, 783.99, 1046.5, 1318.5, 1567.98], 0.085, 0.32)
		"lose":
			s = _arp([392.0, 349.23, 311.13, 261.63], 0.12, 0.24)
		"tribute":
			s = _arp([330.0, 494.0], 0.08, 0.24)
		"combo":
			var lv: int = clampi(int(params.get("level", 1)), 1, 12)
			s = _arp([440.0 * pow(1.05946, lv * 2), 440.0 * pow(1.05946, (lv + 4) * 2)], 0.045, 0.26)
		"voice_blip":
			var base := 320.0 if str(params.get("gender", "male")) == "female" else 195.0
			s = _arp([base, base * 1.26, base * 1.12], 0.055, 0.22)
		_:
			s = _tone([600.0], 0.04, "square", 0.2)
	_sfx_buf.append_array(s)


func _tone(freqs: Array, dur: float, wave: String, amp: float) -> Array[float]:
	var out: Array[float] = []
	var total := int(SR * dur)
	var seg := int(total / freqs.size())
	for fi in range(freqs.size()):
		var f := float(freqs[fi])
		for k in range(seg):
			var t := float(k) / SR
			var env := clampf(1.0 - float(k) / float(seg) * 0.9, 0.05, 1.0)
			var v := _square(t * f) if wave == "square" else _tri(t * f)
			out.append(v * amp * env)
	return out


func _arp(freqs: Array, note_dur: float, amp: float) -> Array[float]:
	var out: Array[float] = []
	for f in freqs:
		var n := int(SR * note_dur)
		for k in range(n):
			var t := float(k) / SR
			var env := clampf(1.0 - float(k) / float(n) * 0.8, 0.1, 1.0)
			out.append(_square(t * float(f)) * amp * env)
	return out


func _sweep(f0: float, f1: float, dur: float, wave: String, amp: float) -> Array[float]:
	var out: Array[float] = []
	var n := int(SR * dur)
	var phase := 0.0
	for k in range(n):
		var t := float(k) / SR
		var f := f0 + (f1 - f0) * (float(k) / float(n))
		phase += f / SR
		var env := clampf(1.0 - float(k) / float(n), 0.0, 1.0)
		var v := _square(phase) if wave == "square" else _tri(phase)
		out.append(v * amp * env)
	return out


func _noise_burst(dur: float, amp: float) -> Array[float]:
	var out: Array[float] = []
	var n := int(SR * dur)
	for k in range(n):
		var env := clampf(1.0 - float(k) / float(n), 0.0, 1.0)
		out.append(_noise() * amp * env)
	return out
