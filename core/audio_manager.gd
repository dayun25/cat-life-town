extends Node

## 全局音频管理器（Autoload）
## 读取偏好后再启动播放。背景、环境声与音效分轨控制。

const AUDIO_DIR := "res://assets/audio/"

const SFX_FILES: Dictionary = {
	"serve_bell": "stage_sparkle.wav",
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

const BGM_PLAYLIST := [
	["温泉小街", "bgm_hot_springs_town.ogg"],
	["月亮靠岸", "bgm_moon_pier.ogg"],
	["翻面正好", "bgm_skillet.ogg"],
]
const SETTINGS_PATH := "user://settings.cfg"
const SFX_POOL_SIZE := 8
var bgm_enabled := true
var sfx_enabled := true
var vibration_enabled := true
var levels := {"Master": 0.8, "BGM": 0.7, "SFX": 0.85}
var _bgm_player: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_cursor := 0
var _streams := {}
var _cooldowns := {}
var _bgm_idx := 0
var _location := ""
var _blend: Tween
var _ambience_blend: Tween
var _soundscape := ""
var _shutting_down := false
var _quit_pending := false
var _app_paused := false
var _window_unfocused := false
var _suspended := false
var _resume_bgm := false
var _resume_ambience := false
var _resume_blend := false
var _resume_ambience_blend := false
var _pending_refresh := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	bgm_enabled = cfg.get_value("audio", "music", true)
	sfx_enabled = cfg.get_value("audio", "sound", true)
	vibration_enabled = cfg.get_value("controls", "vibrate", true)
	for bus in levels:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
		set_volume(bus, cfg.get_value("audio", bus, levels[bus]), false)
	_bgm_player = _make_player("BGM")
	_ambience = _make_player("SFX")
	for i in SFX_POOL_SIZE:
		_sfx_pool.append(_make_player("SFX"))
	_sync_mutes()
	_bind_events.call_deferred()


func _make_player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


func _bind_events() -> void:
	MiniGameBridge.minigame_requested.connect(_enter_shop)
	MiniGameBridge.minigame_completed.connect(_leave_shop)
	MiniGameBridge.launch_failed.connect(_leave_shop)
	TimeWeatherManager.phase_changed.connect(_refresh)
	TimeWeatherManager.weather_changed.connect(_refresh)
	_refresh()


func _enter_shop(ctx: MiniGameContext) -> void:
	_location = ctx.building_id
	_refresh()


func _leave_shop(_result: Variant) -> void:
	_location = ""
	_refresh()


func is_suspended() -> bool:
	return _suspended


func can_vibrate_now() -> bool:
	return vibration_enabled and not _shutting_down and not _suspended


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_app_paused = true
			_sync_suspension()
		NOTIFICATION_APPLICATION_RESUMED:
			_app_paused = false
			_sync_suspension()
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_window_unfocused = true
			_sync_suspension()
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_window_unfocused = false
			_sync_suspension()


func _sync_suspension() -> void:
	if _shutting_down:
		return
	var want_suspended: bool = _app_paused or _window_unfocused
	if want_suspended == _suspended:
		return
	_suspended = want_suspended
	if _suspended:
		_resume_bgm = is_instance_valid(_bgm_player) and _bgm_player.playing and not _bgm_player.stream_paused
		if _resume_bgm:
			_bgm_player.stream_paused = true
		_resume_ambience = is_instance_valid(_ambience) and _ambience.playing and not _ambience.stream_paused
		if _resume_ambience:
			_ambience.stream_paused = true
		_resume_blend = _blend != null and _blend.is_valid() and _blend.is_running()
		if _resume_blend:
			_blend.pause()
		_resume_ambience_blend = _ambience_blend != null and _ambience_blend.is_valid() and _ambience_blend.is_running()
		if _resume_ambience_blend:
			_ambience_blend.pause()
		# 短音效直接停止而不暂停，恢复前台时不重放旧音效。
		for p in _sfx_pool:
			if is_instance_valid(p):
				p.stop()
	else:
		_sync_mutes()
		if _resume_bgm and is_instance_valid(_bgm_player) and _bgm_player.stream != null:
			_bgm_player.stream_paused = false
		if _resume_ambience and is_instance_valid(_ambience) and _ambience.stream != null:
			_ambience.stream_paused = false
		if _resume_blend and _blend != null and _blend.is_valid():
			_blend.play()
		if _resume_ambience_blend and _ambience_blend != null and _ambience_blend.is_valid():
			_ambience_blend.play()
		_resume_bgm = false
		_resume_ambience = false
		_resume_blend = false
		_resume_ambience_blend = false
		if _pending_refresh:
			_pending_refresh = false
			_refresh()


func _refresh(_id := "", _name := "", _tint := Color.WHITE) -> void:
	if _shutting_down:
		return
	if _suspended:
		_pending_refresh = true
		return
	var kitchen := _location in ["shop_grilled_fish", "shop_dog_bbq", "shop_cat_meal"]
	var hot_spring := _location in ["shop_grooming", "shop_capybara_onsen"]
	var track := 1 if TimeWeatherManager.current_phase_id in ["night", "evening"] else 0
	var ambience := "rain" if TimeWeatherManager.current_weather == "rainy" else "sea"
	if kitchen:
		track = 2
		ambience = "hearth"
	elif hot_spring:
		track = 0
		ambience = "spring"
	_set_music(track)
	if ambience != _soundscape:
		_soundscape = ambience
		if _ambience_blend:
			_ambience_blend.kill()
		_ambience_blend = _crossfade(_ambience, "amb_%s.ogg" % ambience, -7.0)


func _set_music(idx: int) -> void:
	if _bgm_idx == idx and _bgm_player.stream != null:
		return
	_bgm_idx = idx
	if _blend:
		_blend.kill()
	_blend = _crossfade(_bgm_player, BGM_PLAYLIST[idx][1], -10.0)


func _crossfade(player: AudioStreamPlayer, file: String, volume: float) -> Tween:
	# 无头测试不创建活跃的音频解码器；单独用可渲染窗口验证音频生命周期。
	if _shutting_down or _suspended or DisplayServer.get_name() == "headless":
		return null
	var stream := load(AUDIO_DIR + file) as AudioStreamOggVorbis
	if stream == null:
		return null
	stream.loop = true
	var fade := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	if player.playing:
		fade.tween_property(player, "volume_db", -48.0, 0.28)
	fade.tween_callback(func() -> void:
		player.stop()
		player.stream = stream
		player.volume_db = -48.0
		player.play()
	)
	fade.tween_property(player, "volume_db", volume, 0.5)
	return fade


func next_bgm_track() -> String:
	set_bgm_enabled(true)
	_set_music((_bgm_idx + 1) % BGM_PLAYLIST.size())
	return get_current_bgm_title()


func get_current_bgm_title() -> String:
	return BGM_PLAYLIST[_bgm_idx][0]


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music", bgm_enabled)
	cfg.set_value("audio", "sound", sfx_enabled)
	cfg.set_value("controls", "vibrate", vibration_enabled)
	for bus in levels:
		cfg.set_value("audio", bus, levels[bus])
	if cfg.save(SETTINGS_PATH) != OK:
		GameManager.show_toast("偏好暂时无法保存，请检查存储空间。")


func set_volume(bus: String, value: float, persist := true) -> void:
	if not levels.has(bus):
		return
	levels[bus] = clampf(value, 0.0, 1.0)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus), linear_to_db(levels[bus]) if levels[bus] > 0.0 else -80.0)
	if persist:
		save_settings()


func _sync_mutes() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index("BGM"), not bgm_enabled)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("SFX"), not sfx_enabled)


func set_bgm_enabled(enabled: bool) -> void:
	bgm_enabled = enabled
	_sync_mutes()
	save_settings()


func set_sfx_enabled(enabled: bool) -> void:
	sfx_enabled = enabled
	_sync_mutes()
	save_settings()


func toggle_mute() -> bool:
	bgm_enabled = is_muted()
	sfx_enabled = bgm_enabled
	_sync_mutes()
	save_settings()
	return bgm_enabled


func is_muted() -> bool:
	return not (bgm_enabled or sfx_enabled)


func vibrate(duration_ms := 20) -> void:
	if can_vibrate_now() and OS.has_feature("mobile"):
		Input.vibrate_handheld(duration_ms)


func play_sfx(sfx_key: String, volume_db: float = -2.0, pitch_jitter: float = 0.05, min_interval_sec: float = 0.0) -> void:
	if _shutting_down or _suspended or not sfx_enabled or DisplayServer.get_name() == "headless" or not SFX_FILES.has(sfx_key):
		return
	var now := Time.get_ticks_msec() * 0.001
	if now - float(_cooldowns.get(sfx_key, -999.0)) < min_interval_sec:
		return
	_cooldowns[sfx_key] = now
	if not _streams.has(sfx_key):
		_streams[sfx_key] = load(AUDIO_DIR + SFX_FILES[sfx_key])
	var player := _sfx_pool[_sfx_cursor]
	for p in _sfx_pool:
		if not p.playing:
			player = p
			break
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_pool.size()
	player.stream = _streams[sfx_key]
	player.volume_db = volume_db
	player.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	player.play()


## 正常退出前先停止所有播放器并解除流引用，让混音线程异步完成当前缓冲周期后再退出，不阻塞主线程。
func prepare_for_quit() -> void:
	_shutting_down = true
	_pending_refresh = false
	_resume_bgm = false
	_resume_ambience = false
	_resume_blend = false
	_resume_ambience_blend = false
	if _blend:
		_blend.kill()
		_blend = null
	if _ambience_blend:
		_ambience_blend.kill()
		_ambience_blend = null
	for player in [_bgm_player, _ambience] + _sfx_pool:
		if is_instance_valid(player):
			player.stop()
			player.stream = null
	_streams.clear()


func quit_cleanly(exit_code: int = 0) -> void:
	if _quit_pending:
		return
	_quit_pending = true
	prepare_for_quit()
	var tree := get_tree()
	if tree == null:
		return
	if DisplayServer.get_name() == "headless":
		tree.quit(exit_code)
		return
	# 等待约 2~5 个混音周期（~50ms，暂停态下同样生效）让音频线程释放 Ogg 播放实例后再退出。
	tree.create_timer(0.05, true).timeout.connect(func() -> void:
		if is_instance_valid(tree):
			tree.quit(exit_code)
	, CONNECT_ONE_SHOT)


func _exit_tree() -> void:
	if MiniGameBridge != null:
		if MiniGameBridge.minigame_requested.is_connected(_enter_shop):
			MiniGameBridge.minigame_requested.disconnect(_enter_shop)
		if MiniGameBridge.minigame_completed.is_connected(_leave_shop):
			MiniGameBridge.minigame_completed.disconnect(_leave_shop)
		if MiniGameBridge.launch_failed.is_connected(_leave_shop):
			MiniGameBridge.launch_failed.disconnect(_leave_shop)
	if TimeWeatherManager != null:
		if TimeWeatherManager.phase_changed.is_connected(_refresh):
			TimeWeatherManager.phase_changed.disconnect(_refresh)
		if TimeWeatherManager.weather_changed.is_connected(_refresh):
			TimeWeatherManager.weather_changed.disconnect(_refresh)
	prepare_for_quit()
	_sfx_pool.clear()
