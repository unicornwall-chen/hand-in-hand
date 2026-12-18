extends Node

var _bgm_player: AudioStreamPlayer
var _sfx_players: Array[AudioStreamPlayer] = []
var _current_bgm: String = ""

const BGM_PATHS := {
	"title": "res://assets/audio/bgm_title.ogg",
	"ch1": "res://assets/audio/bgm_ch1.ogg",
	"ch2": "res://assets/audio/bgm_ch2.ogg",
	"ch3": "res://assets/audio/bgm_ch3.ogg",
	"ch4": "res://assets/audio/bgm_ch4.ogg",
	"ch5": "res://assets/audio/bgm_ch5.ogg",
	"day": "res://assets/audio/bgm_day.ogg",
	"night": "res://assets/audio/bgm_night.ogg",
}

const SFX_PATHS := {
	"tap": "res://assets/audio/sfx_tap.ogg",
	"btn": "res://assets/audio/sfx_btn.ogg",
	"interact": "res://assets/audio/sfx_interact.ogg",
	"skill": "res://assets/audio/sfx_skill.ogg",
	"rescue": "res://assets/audio/sfx_rescue.ogg",
	"shard": "res://assets/audio/sfx_shard.ogg",
	"ping": "res://assets/audio/sfx_ping.ogg",
	"connect": "res://assets/audio/sfx_connect.ogg",
	"handhold": "res://assets/audio/sfx_handhold.ogg",
	"timeout": "res://assets/audio/sfx_timeout.ogg",
	"wrong": "res://assets/audio/sfx_wrong.ogg",
}

var _sfx_cache: Dictionary = {}

func _ready() -> void:
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.bus = "Master"
	add_child(_bgm_player)
	for i in range(6):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_sfx_players.append(p)
	for k in SFX_PATHS.keys():
		if ResourceLoader.exists(SFX_PATHS[k]):
			_sfx_cache[k] = load(SFX_PATHS[k])
	apply_volumes()

func apply_volumes() -> void:
	var bgm_v: float = clampf(float(SaveManager.settings.get("bgm_volume", 0.75)), 0.0, 1.0)
	_bgm_player.volume_db = -80.0 if bgm_v <= 0.01 else linear_to_db(bgm_v * 0.65)

func play_bgm(track: String) -> void:
	if track == _current_bgm and _bgm_player.playing:
		return
	if not BGM_PATHS.has(track):
		return
	var path: String = BGM_PATHS[track]
	if not ResourceLoader.exists(path):
		return
	var stream = load(path)
	if stream is AudioStreamOggVorbis:
		stream.loop = true
	_bgm_player.stream = stream
	apply_volumes()
	_bgm_player.play()
	_current_bgm = track

func play_sfx(sfx_name: String) -> void:
	var sfx_v: float = clampf(float(SaveManager.settings.get("sfx_volume", 0.85)), 0.0, 1.0)
	if sfx_v <= 0.01 or not _sfx_cache.has(sfx_name):
		return
	for p in _sfx_players:
		if not p.playing:
			p.stream = _sfx_cache[sfx_name]
			p.volume_db = linear_to_db(sfx_v * 0.85)
			p.play()
			return
	_sfx_players[0].stream = _sfx_cache[sfx_name]
	_sfx_players[0].volume_db = linear_to_db(sfx_v * 0.85)
	_sfx_players[0].play()
