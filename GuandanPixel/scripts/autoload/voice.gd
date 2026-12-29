extends Node
## 男女配音管理：优先播放 edge-tts 生成的 MP3，缺失时降级为合成语音哔声 + 字幕

signal subtitle(text: String, voice_id: String, gender: String)

const VOICE_ROOT := "res://assets/voice/"
var enabled: bool = true
var volume_db: float = 0.0
var _players: Array[AudioStreamPlayer] = []
var _cache: Dictionary = {}
var _next_player: int = 0


func _ready() -> void:
	for i in range(4):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_players.append(p)


func _load(voice_id: String, line: String) -> AudioStream:
	var key := voice_id + "_" + line
	if _cache.has(key):
		return _cache[key]
	var path := VOICE_ROOT + key + ".mp3"
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path) as AudioStream
	_cache[key] = stream
	return stream


## voice_id 取值 male_a / male_b / female_a / female_b
func speak(voice_id: String, line: String, display_text: String = "", gender: String = "") -> void:
	if voice_id.is_empty():
		voice_id = "female_a" if gender == "female" else "male_a"
	if gender.is_empty():
		gender = "female" if voice_id.begins_with("female") else "male"
	if not display_text.is_empty():
		subtitle.emit(display_text, voice_id, gender)
	if not enabled:
		return
	var stream := _load(voice_id, line)
	var p := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	p.stop()
	if stream != null:
		p.stream = stream
		p.volume_db = volume_db
		p.play()
	else:
		AudioFX.play("voice_blip", {"gender": gender})


func speak_seat(seat_cfg: Dictionary, line: String, display_text: String = "") -> void:
	var vid := str(seat_cfg.get("voice_id", "male_a"))
	var gender := str(seat_cfg.get("gender", "male"))
	speak(vid, line, display_text, gender)
