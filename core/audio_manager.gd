extends Node

## 全局音频管理器（Autoload）
## 统一管理主城多曲目循环 BGM（CC0 长曲目轮播）、多通道 SFX 对象池与静音/切歌开关；
## 后期可直接用同名素材覆盖 res://assets/audio/，零代码改动。

const AUDIO_DIR := "res://assets/audio/"

const SFX_FILES: Dictionary = {
	"ui_click": "ui_click.wav",
	"build_place": "build_place.wav",
	"coin_earn": "coin_earn.wav",
	"chop_meat": "chop_meat.wav",
	"bowl_plop": "bowl_plop.wav",
	"grill_sizzle": "grill_sizzle.wav",
	"grill_flip": "grill_flip.wav",
	"water_splash": "water_splash.wav",
	"bubble_pop": "bubble_pop.wav",
	"dryer_wind": "dryer_wind.wav",
	"cat_happy": "cat_happy.wav",
	"cat_grumpy": "cat_grumpy.wav",
	"mischief_alert": "mischief_alert.wav",
	"stage_sparkle": "stage_sparkle.wav",
}

const BGM_PLAYLIST: Array[Dictionary] = [
	{"file": "bgm_hot_springs_town.ogg", "title": "温泉小街"},
]
const FALLBACK_BGM := "bgm_town_lofi.wav"
const SFX_POOL_SIZE: int = 8

var bgm_enabled: bool = true
var sfx_enabled: bool = true

var _bgm_player: AudioStreamPlayer
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _streams: Dictionary = {}
var _cooldowns: Dictionary = {}
var _available_bgm: Array[Dictionary] = []
var _bgm_idx: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.volume_db = -10.0
	_bgm_player.finished.connect(_on_bgm_finished)
	add_child(_bgm_player)

	for _i in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_sfx_pool.append(p)

	_preload_all()
	_discover_bgm()
	play_bgm()


func _preload_all() -> void:
	for key in SFX_FILES.keys():
		var path: String = AUDIO_DIR + str(SFX_FILES[key])
		if ResourceLoader.exists(path):
			_streams[key] = load(path)


func _discover_bgm() -> void:
	_available_bgm.clear()
	for entry in BGM_PLAYLIST:
		var path := AUDIO_DIR + str(entry["file"])
		if ResourceLoader.exists(path):
			_available_bgm.append({"path": path, "title": str(entry["title"])})
	if _available_bgm.is_empty():
		var fb := AUDIO_DIR + FALLBACK_BGM
		if ResourceLoader.exists(fb):
			_available_bgm.append({"path": fb, "title": "默认小镇"})


func play_bgm() -> void:
	if not bgm_enabled or _available_bgm.is_empty():
		return
	var entry: Dictionary = _available_bgm[_bgm_idx % _available_bgm.size()]
	var stream := load(str(entry["path"]))
	if stream == null:
		return

	# 若只有 1 首曲目则单曲循环；有多首长曲目时关闭单曲循环，播完自动轮播下一首！
	var single_track := _available_bgm.size() <= 1
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = single_track
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = single_track
	elif stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD if single_track else AudioStreamWAV.LOOP_DISABLED
		wav.loop_begin = 0
		if wav.mix_rate > 0:
			var bytes_per_sample := 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
			var channels := 2 if wav.stereo else 1
			wav.loop_end = wav.data.size() / maxi(1, bytes_per_sample * channels)

	if _bgm_player.stream != stream:
		_bgm_player.stream = stream
		_bgm_player.play()
	elif not _bgm_player.playing:
		_bgm_player.play()


func _on_bgm_finished() -> void:
	if not bgm_enabled or _available_bgm.is_empty():
		return
	_bgm_idx = (_bgm_idx + 1) % _available_bgm.size()
	play_bgm()


func next_bgm_track() -> String:
	if _available_bgm.is_empty():
		return "无曲目"
	_bgm_idx = (_bgm_idx + 1) % _available_bgm.size()
	bgm_enabled = true
	play_bgm()
	return get_current_bgm_title()


func get_current_bgm_title() -> String:
	if _available_bgm.is_empty():
		return ""
	return str(_available_bgm[_bgm_idx % _available_bgm.size()]["title"])


func set_bgm_enabled(enabled: bool) -> void:
	bgm_enabled = enabled
	if bgm_enabled:
		play_bgm()
	elif _bgm_player.playing:
		_bgm_player.stop()


func set_sfx_enabled(enabled: bool) -> void:
	sfx_enabled = enabled


func toggle_mute() -> bool:
	var next_state := not (bgm_enabled or sfx_enabled)
	set_bgm_enabled(next_state)
	set_sfx_enabled(next_state)
	return next_state


func is_muted() -> bool:
	return not bgm_enabled and not sfx_enabled


func play_sfx(sfx_key: String, volume_db: float = -2.0, pitch_jitter: float = 0.05, min_interval_sec: float = 0.0) -> void:
	if not sfx_enabled:
		return
	var stream: AudioStream = _streams.get(sfx_key)
	if stream == null:
		return

	if min_interval_sec > 0.0:
		var now := Time.get_ticks_msec() * 0.001
		var last: float = float(_cooldowns.get(sfx_key, -999.0))
		if now - last < min_interval_sec:
			return
		_cooldowns[sfx_key] = now

	var player: AudioStreamPlayer = _sfx_pool[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_pool.size()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter) if pitch_jitter > 0.0 else 1.0
	player.play()
