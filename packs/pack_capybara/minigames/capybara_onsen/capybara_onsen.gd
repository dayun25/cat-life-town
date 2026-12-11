extends Control

## 暖汤柚子温泉屋小游戏控制器（竖屏 9:16 适配 · 30 秒「暖汤调温 & 叠柚子」）

const SHIFT_DURATION: float = 30.0
const TEMP_MIN: float = 34.0
const TEMP_MAX: float = 46.0
const SWEET_MIN: float = 39.0
const SWEET_MAX: float = 42.0
const MIN_REWARD_COINS: int = 160
const MAX_REWARD_COINS: int = 320
const FEVER_DURATION: float = 60.0

var _context: MiniGameContext
var _running: bool = false
var _time_left: float = SHIFT_DURATION
var _elapsed: float = 0.0

var _water_temp: float = 40.5
var _sweet_time: float = 0.0
var _yuzu_stacked: int = 0
var _combo: int = 0
var _best_combo: int = 0
var _score: float = 0.0
var _hot_cd: float = 0.0
var _cold_cd: float = 0.0

@onready var _back_btn: Button = $RootVBox/TopBar/BackBtn
@onready var _title_label: Label = $RootVBox/TopBar/TitleLabel
@onready var _timer_label: Label = $RootVBox/StatsRow/TimerLabel
@onready var _yuzu_label: Label = $RootVBox/StatsRow/YuzuLabel
@onready var _temp_label: Label = $RootVBox/StatsRow/TempLabel
@onready var _stage: Control = $RootVBox/StagePanel/OnsenStage
@onready var _tip_label: Label = $RootVBox/TipLabel
@onready var _hot_btn: Button = $RootVBox/ControlsRow/HotWaterBtn
@onready var _cold_btn: Button = $RootVBox/ControlsRow/ColdWaterBtn


func _ready() -> void:
	SafeAreaHelper.apply_to_control($RootVBox, 24.0, 28.0, -24.0, -28.0)
	_back_btn.pressed.connect(_on_back_pressed)
	_hot_btn.pressed.connect(_on_hot_pressed)
	_cold_btn.pressed.connect(_on_cold_pressed)
	if _stage.has_signal("yuzu_tapped"):
		_stage.connect("yuzu_tapped", _on_yuzu_tapped)

	StorybookUI.style_cta_button(_back_btn, "wood", 16)
	StorybookUI.style_cta_button(_hot_btn, "coral", 20)
	StorybookUI.style_cta_button(_cold_btn, "mint", 20)

	_sync_stage()
	_refresh_hud()


func start_with_context(ctx: MiniGameContext) -> void:
	_context = ctx
	_running = true
	_time_left = SHIFT_DURATION
	_elapsed = 0.0
	_water_temp = 40.5
	_sweet_time = 0.0
	_yuzu_stacked = 0
	_combo = 0
	_best_combo = 0
	_score = 0.0
	_hot_cd = 0.0
	_cold_cd = 0.0

	var lv: int = ctx.building_level if ctx != null else 1
	_title_label.text = "暖汤柚子温泉屋 Lv.%d" % lv
	_tip_label.text = "把水温稳在 39°C–42°C 黄金暖汤区，同时点击池中漂浮的柚子叠到水豚头顶！"
	if _stage.has_method("reset_stage"):
		_stage.call("reset_stage")
	_sync_stage()
	_refresh_hud()


func _process(delta: float) -> void:
	if not _running:
		return

	_elapsed += delta
	_time_left = maxf(0.0, _time_left - delta)
	_hot_cd = maxf(0.0, _hot_cd - delta)
	_cold_cd = maxf(0.0, _cold_cd - delta)

	# 温和自然散热 + 柔和泉脉波动，让控温节奏治愈又有互动感
	var thermal_wave: float = sin(_elapsed * 0.85) * 0.48 + cos(_elapsed * 0.37) * 0.25
	var drift: float = (-0.52 + thermal_wave) * delta
	_water_temp = clampf(_water_temp + drift, TEMP_MIN, TEMP_MAX)

	var in_sweet: bool = _is_in_sweet_zone()
	if in_sweet:
		_sweet_time += delta
		_score += 5.5 * delta
	else:
		_combo = 0

	_sync_stage()
	_refresh_hud()

	if _time_left <= 0.0:
		_finish_shift()


func _on_hot_pressed() -> void:
	if not _running or _hot_cd > 0.0:
		return
	_hot_cd = 0.16
	_water_temp = clampf(_water_temp + 1.6, TEMP_MIN, TEMP_MAX)
	AudioManager.play_sfx("water_splash", -2.0, 0.08)
	Input.vibrate_handheld(12)
	if _stage.has_method("trigger_hot_pour"):
		_stage.call("trigger_hot_pour")
	if _is_in_sweet_zone():
		_tip_label.text = "注入滚烫桧木温泉水！水温 %.1f°C，正处于黄金暖汤区~" % _water_temp
	elif _water_temp > SWEET_MAX:
		_tip_label.text = "哎呀有点烫啦 (%.1f°C)！快点「兑凉水」调回 39°C–42°C！" % _water_temp
	else:
		_tip_label.text = "添了一勺热汤 (%.1f°C)，水豚惬意地眨了眨眼~" % _water_temp
	_sync_stage()
	_refresh_hud()


func _on_cold_pressed() -> void:
	if not _running or _cold_cd > 0.0:
		return
	_cold_cd = 0.16
	_water_temp = clampf(_water_temp - 1.6, TEMP_MIN, TEMP_MAX)
	AudioManager.play_sfx("water_splash", -2.5, 0.10)
	Input.vibrate_handheld(12)
	if _stage.has_method("trigger_cold_splash"):
		_stage.call("trigger_cold_splash")
	if _is_in_sweet_zone():
		_tip_label.text = "兑入清爽山泉水！水温 %.1f°C，刚刚好暖呼呼~" % _water_temp
	elif _water_temp < SWEET_MIN:
		_tip_label.text = "水温偏凉啦 (%.1f°C)！快点「添热汤」回温~" % _water_temp
	else:
		_tip_label.text = "轻轻降温到 %.1f°C，蒸气柔和下来啦！" % _water_temp
	_sync_stage()
	_refresh_hud()


func _on_yuzu_tapped(world_pos: Vector2) -> void:
	if not _running:
		return
	var in_sweet: bool = _is_in_sweet_zone()
	_yuzu_stacked += 1
	if in_sweet:
		_combo += 1
		_best_combo = maxi(_best_combo, _combo)
	else:
		_combo = 1

	var gain: float = (26.0 + float(mini(_combo, 6)) * 4.0) if in_sweet else 14.0
	_score += gain
	AudioManager.play_sfx("stage_sparkle", -1.5, 0.06)
	AudioManager.play_sfx("bubble_pop", -4.0, 0.08)
	Input.vibrate_handheld(16)

	var bonus_txt: String = "+%d 黄金连击!" % int(gain) if (in_sweet and _combo >= 2) else "+%d 叠柚子!" % int(gain)
	if _stage.has_method("trigger_yuzu_stacked"):
		_stage.call("trigger_yuzu_stacked", world_pos, bonus_txt, in_sweet)

	if in_sweet:
		_tip_label.text = "稳稳叠上第 %d 颗黄金柚子！连击 x%d，水豚情绪稳如泰山~" % [_yuzu_stacked, _combo]
	else:
		_tip_label.text = "叠上第 %d 颗柚子！先调回 39°C–42°C 可享双倍暖汤连击分哦~" % _yuzu_stacked
	_sync_stage()
	_refresh_hud()


func _is_in_sweet_zone() -> bool:
	return _water_temp >= SWEET_MIN and _water_temp <= SWEET_MAX


func _compute_stars() -> int:
	var sweet_ratio: float = clampf(_sweet_time / maxf(_elapsed, 1.0), 0.0, 1.0)
	if _score >= 220.0 or (_yuzu_stacked >= 6 and sweet_ratio >= 0.55):
		return 3
	if _score >= 110.0 or _yuzu_stacked >= 3 or sweet_ratio >= 0.40:
		return 2
	return 1


func _compute_reward_coins() -> int:
	var raw: int = 160 + int(round(_score * 0.52))
	return clampi(raw, MIN_REWARD_COINS, MAX_REWARD_COINS)


func _sync_stage() -> void:
	if _stage == null:
		return
	_stage.set("water_temp", _water_temp)
	_stage.set("stacked_yuzus", _yuzu_stacked)
	_stage.set("combo_count", _combo)
	_stage.set("is_running", _running)


func _refresh_hud() -> void:
	if _timer_label == null:
		return
	_timer_label.text = "⏱ 倒计时: %02ds" % ceili(_time_left)
	_yuzu_label.text = "🍊 叠柚子: %d  |  连击 x%d" % [_yuzu_stacked, _combo]

	if _water_temp < SWEET_MIN:
		_temp_label.text = "🌡 %.1f°C 偏凉(添热汤!)" % _water_temp
		_temp_label.add_theme_color_override("font_color", Color("#3E779E"))
	elif _water_temp <= SWEET_MAX:
		_temp_label.text = "🌡 %.1f°C ★黄金暖汤区★" % _water_temp
		_temp_label.add_theme_color_override("font_color", Color("#C97A18"))
	else:
		_temp_label.text = "🌡 %.1f°C 过烫(兑凉水!)" % _water_temp
		_temp_label.add_theme_color_override("font_color", Color("#D14228"))


func _finish_shift() -> void:
	_running = false
	_sync_stage()
	var stars: int = _compute_stars()
	var coins: int = _compute_reward_coins()

	AudioManager.play_sfx("serve_bell", -1.5, 0.03)
	AudioManager.play_sfx("stage_sparkle", -1.2, 0.03)
	AudioManager.play_sfx("coin_earn", -1.0, 0.04)

	var res := MiniGameResult.new()
	res.building_id = _context.building_id if (_context != null and _context.building_id != "") else "shop_capybara_onsen"
	res.completed = true
	res.stars = stars
	res.coins_earned = coins
	res.fever_duration_sec = FEVER_DURATION

	# 达成 2 星及以上且尚未收集「温泉水豚」时，热腾腾的柚子汤会吸引温泉水豚入住小镇！
	if stars >= 2 and ResidentManager.species_catalog.has("capybara_onsen") and not ResidentManager.has_collected_species("capybara_onsen"):
		res.rescued_species_id = "capybara_onsen"

	GameManager.show_toast("暖汤柚子温泉屋圆满收官！叠出 %d 颗柚子，获得 +%d 小鱼干与 60 秒热潮 x2！" % [_yuzu_stacked, coins])
	MiniGameBridge.finish_minigame(res)
	queue_free()


func _on_back_pressed() -> void:
	AudioManager.play_sfx("ui_click")
	_running = false
	_sync_stage()
	var has_progress: bool = _yuzu_stacked > 0 or _sweet_time >= 5.0
	var res := MiniGameResult.new()
	res.building_id = _context.building_id if (_context != null and _context.building_id != "") else "shop_capybara_onsen"
	res.completed = has_progress
	res.stars = 1 if has_progress else 0
	res.coins_earned = maxi(80, int(round(_score * 0.45))) if has_progress else 0
	res.fever_duration_sec = 30.0 if has_progress else 0.0
	MiniGameBridge.finish_minigame(res)
	queue_free()
