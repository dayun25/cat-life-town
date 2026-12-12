extends Control

## 暖汤柚子温泉屋小游戏控制器（P1-04/P1-14/P2-03/P2-05/P2-06/P3-07/P3-08）
## 全新独立疗愈玩法：安静照料 3 只泡汤水豚（观察姿态：微抖淋暖汤 / 脸红敷凉巾 / 打盹分配叠柚子）+ 温泉纪念合照！
## 整改要点：
## - P1-04：彻底移除自然时间涨分与“摘 1 颗柚子提前保底 80 金币+热潮”；零照料超时返回 completed=false；中退仅结已完成照料无热潮
## - P1-14：全部改用 AudioManager 已注册音效键（water_splash / bubble_pop / bowl_plop / cat_happy / stage_sparkle / coin_earn）
## - P2-03：店员提供照料额外小费与更充裕的水豚心愿响应时间
## - P2-05：彻底与狗狗烧烤摊区隔，零按钮狂点压力，主打安静观察 + 柚子分配 + 拍立得纪念合照
## - P2-06：拍合照留 0.75s 闪光相框定格演出；VIP/节庆真实演出；不发重复结算 Toast
## - P3-07/P3-08：1/2/3 照料工具、空格/回车拍合照、Esc 返回 + 高对比度按钮

const SHIFT_DURATION: float = 35.0
const PHOTO_UNLOCK_CARES: int = 5
const FEVER_DURATION: float = 60.0
const CARE_TYPES: Array[String] = ["warm_ladle", "cool_towel", "yuzu_stack"]

var _context: MiniGameContext
var _building_id: String = "shop_capybara_onsen"
var _shop_level: int = 1
var _staff_profile: Dictionary = {}
var _is_vip: bool = false
var _is_festival: bool = false
var _vip_persona: Dictionary = {}

var _running: bool = false
var _is_finished: bool = false
var _photo_taking: bool = false
var _photo_timer: float = 0.0
var _time_left: float = SHIFT_DURATION

var _capybaras: Array[Dictionary] = []
var _care_done: int = 0
var _yuzu_distributed: int = 0
var _streak: int = 0
var _best_streak: int = 0
var _total_coins: int = 0
var _featured_premium := 0
var _need_spawn_cd: float = 0.0
var _app_paused: bool = false
var _window_unfocused: bool = false

@onready var _back_btn: Button = $RootVBox/TopBar/BackBtn
@onready var _title_label: Label = $RootVBox/TopBar/TitleLabel
@onready var _info_banner: Label = $RootVBox/InfoBanner
@onready var _timer_label: Label = $RootVBox/StatsRow/TimerLabel
@onready var _care_label: Label = $RootVBox/StatsRow/CareLabel
@onready var _serenity_label: Label = $RootVBox/StatsRow/SerenityLabel
@onready var _stage: Control = $RootVBox/StagePanel/OnsenStage
@onready var _tip_label: Label = $RootVBox/TipLabel
@onready var _warm_btn: Button = $RootVBox/ControlsVBox/ControlsRow/WarmLadleBtn
@onready var _cool_btn: Button = $RootVBox/ControlsVBox/ControlsRow/CoolTowelBtn
@onready var _yuzu_btn: Button = $RootVBox/ControlsVBox/ControlsRow/PlaceYuzuBtn
@onready var _photo_btn: Button = $RootVBox/ControlsVBox/PhotoBtn


func _ready() -> void:
	SafeAreaHelper.apply_to_control($RootVBox, 20.0, 20.0, -20.0, -20.0)
	_back_btn.pressed.connect(_on_back_pressed)
	_warm_btn.pressed.connect(func(): _perform_care_action("warm_ladle"))
	_cool_btn.pressed.connect(func(): _perform_care_action("cool_towel"))
	_yuzu_btn.pressed.connect(func(): _perform_care_action("yuzu_stack"))
	_photo_btn.pressed.connect(_on_photo_pressed)
	if _stage.has_signal("yuzu_tapped"):
		_stage.connect("yuzu_tapped", _on_yuzu_tapped)
	if _stage.has_signal("capybara_tapped"):
		_stage.connect("capybara_tapped", _on_capybara_tapped)

	MiniGameHelper.style_accessible_button(_back_btn, "wood", 16)
	MiniGameHelper.style_accessible_button(_warm_btn, "coral", 18)
	MiniGameHelper.style_accessible_button(_cool_btn, "mint", 18)
	MiniGameHelper.style_accessible_button(_yuzu_btn, "gold", 18)
	MiniGameHelper.style_accessible_button(_photo_btn, "gold", 20)

	if _context == null:
		start_with_context(null)


func start_with_context(ctx: MiniGameContext) -> void:
	_context = ctx
	_is_finished = false
	_photo_taking = false
	_photo_timer = 0.0
	_running = true

	_building_id = MiniGameHelper.resolve_building_id(ctx, "shop_capybara_onsen")
	_shop_level = MiniGameHelper.resolve_building_level(ctx, _building_id)
	# 照料和连击已含基础服务收入。整局完成时按开店时的主打补一次差价。
	var featured := RecipeCatalog.get_recipe(MiniGameHelper.get_featured_recipe_id(_building_id))
	var base_price := int(RecipeCatalog.get_recipe("spring_yuzu").price)
	_featured_premium = maxi(0, int(featured.get("price", base_price)) - base_price)
	_staff_profile = MiniGameHelper.resolve_staff_profile(ctx, _building_id)
	_is_vip = MiniGameHelper.is_vip_shift(ctx, _building_id)
	_is_festival = MiniGameHelper.is_festival_shift(ctx)
	_vip_persona = MiniGameHelper.get_vip_persona()

	_time_left = SHIFT_DURATION
	_care_done = 0
	_yuzu_distributed = 0
	_streak = 0
	_best_streak = 0
	_total_coins = 0
	_need_spawn_cd = 0.6
	_photo_btn.visible = false

	_init_capybaras()
	if _stage.has_method("reset_stage"):
		_stage.call("reset_stage")
	_stage.set("is_festival", _is_festival)
	_title_label.text = "暖汤柚子温泉屋 Lv.%d" % _shop_level
	_tip_label.text = "观察水豚心愿：点下方按钮、直接点水豚或气泡，也可点池中漂浮柚子来照料！"
	_sync_stage()
	_refresh_hud()


func _init_capybaras() -> void:
	_capybaras = [
		{"name": "阿柚", "species_id": "capybara_yuzu", "mood_need": "warm_ladle", "need_timer": 9.5, "yuzus": 0, "happy_t": 0.0, "is_vip": false},
		{"name": "汤圆豚", "species_id": "capybara_onsen", "mood_need": "yuzu_stack", "need_timer": 10.5, "yuzus": 0, "happy_t": 0.0, "is_vip": _is_vip},
		{"name": "卡皮巴拉", "species_id": "capybara_yuzu", "mood_need": "bliss", "need_timer": 0.0, "yuzus": 0, "happy_t": 0.0, "is_vip": false},
	]
	if _is_vip:
		_capybaras[1]["name"] = str(_vip_persona.get("name", "VIP贵宾"))


func _is_suspended() -> bool:
	return _app_paused or _window_unfocused


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_app_paused = true
			MiniGameHelper.cancel_held_buttons(self)
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_window_unfocused = true
			MiniGameHelper.cancel_held_buttons(self)
		NOTIFICATION_APPLICATION_RESUMED:
			_app_paused = false
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_window_unfocused = false


func _unhandled_input(event: InputEvent) -> void:
	if _is_finished or _is_suspended():
		return
	if event.is_action_pressed("ui_cancel"):
		accept_event()
		_on_back_pressed()
		return
	if not _running or _photo_taking or not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	match ke.keycode:
		KEY_1:
			accept_event()
			_perform_care_action("warm_ladle")
		KEY_2:
			accept_event()
			_perform_care_action("cool_towel")
		KEY_3:
			accept_event()
			_perform_care_action("yuzu_stack")
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if _photo_btn.visible:
				accept_event()
				_on_photo_pressed()


func _process(delta: float) -> void:
	if _is_finished or _is_suspended():
		return

	if _photo_taking:
		_photo_timer -= delta
		if _photo_timer <= 0.0:
			_finish_shift(true)
		return

	if not _running:
		return

	_time_left = maxf(0.0, _time_left - delta)

	var active_needs: int = 0
	for c in _capybaras:
		if float(c["happy_t"]) > 0.0:
			c["happy_t"] = maxf(0.0, float(c["happy_t"]) - delta)
		if str(c["mood_need"]) != "bliss":
			active_needs += 1
			c["need_timer"] = float(c["need_timer"]) - delta
			if float(c["need_timer"]) <= 0.0:
				# 心愿超时默默切回休息，不给任何免费分，只重置连照
				c["mood_need"] = "bliss"
				_streak = 0

	# 始终保持 1~2 只水豚提出安静照料心愿
	_need_spawn_cd -= delta
	if _need_spawn_cd <= 0.0 and active_needs < 2:
		_assign_next_capy_need()
		_need_spawn_cd = randf_range(1.2, 2.0)

	_sync_stage()
	_refresh_hud()

	if _time_left <= 0.0:
		_finish_shift(_care_done >= 3)


func _assign_next_capy_need() -> void:
	var idle_indices: Array[int] = []
	for i in range(_capybaras.size()):
		if str(_capybaras[i]["mood_need"]) == "bliss":
			idle_indices.append(i)
	if idle_indices.is_empty():
		return
	var pick_idx: int = idle_indices[randi() % idle_indices.size()]
	var next_need: String = CARE_TYPES[randi() % CARE_TYPES.size()]
	var pat_mult: float = float(_staff_profile.get("patience_mult", 1.0))
	_capybaras[pick_idx]["mood_need"] = next_need
	_capybaras[pick_idx]["need_timer"] = 9.5 * pat_mult


func _on_yuzu_tapped(world_pos: Vector2) -> void:
	if not _running or _photo_taking:
		return
	_perform_care_action("yuzu_stack", world_pos)


func _on_capybara_tapped(capy_idx: int) -> void:
	if not _running or _photo_taking or capy_idx < 0 or capy_idx >= _capybaras.size():
		return
	var need: String = str(_capybaras[capy_idx]["mood_need"])
	if need == "bliss":
		_tip_label.text = "「%s」现在正闭眼打呼噜，很惬意哦~" % str(_capybaras[capy_idx]["name"])
		MiniGameHelper.play_sfx_safe("ui_click", -4.0, 0.06)
		return
	_perform_care_action(need, Vector2.ZERO, capy_idx)


func _perform_care_action(care_kind: String, from_pos: Vector2 = Vector2.ZERO, forced_idx: int = -1) -> void:
	if not _running or _photo_taking:
		return

	var target_idx: int = -1
	if forced_idx >= 0 and forced_idx < _capybaras.size() and str(_capybaras[forced_idx]["mood_need"]) == care_kind:
		target_idx = forced_idx
	else:
		# 找最需要该项照料（剩余时间最短）的水豚
		var best_t: float = 999.0
		for i in range(_capybaras.size()):
			if str(_capybaras[i]["mood_need"]) == care_kind and float(_capybaras[i]["need_timer"]) < best_t:
				best_t = float(_capybaras[i]["need_timer"])
				target_idx = i

	if target_idx == -1:
		_streak = 0
		MiniGameHelper.play_sfx_safe("cat_grumpy", -3.5, 0.08)
		_tip_label.text = "此刻没有水豚需要这项照料哦，先看看它们头顶的小气泡吧~"
		_refresh_hud()
		return

	var capy: Dictionary = _capybaras[target_idx]
	capy["mood_need"] = "bliss"
	capy["happy_t"] = 1.4
	if care_kind == "yuzu_stack":
		capy["yuzus"] = int(capy["yuzus"]) + 1
		_yuzu_distributed += 1

	_care_done += 1
	_streak += 1
	_best_streak = maxi(_best_streak, _streak)

	var lv_mult: float = 1.0 + 0.12 * float(_shop_level - 1)
	var vip_mult: float = 1.25 if bool(capy.get("is_vip", false)) else 1.0
	var gain: int = int(round(float(28 + mini(_streak * 4, 24)) * lv_mult * vip_mult))
	_total_coins += gain

	match care_kind:
		"warm_ladle":
			MiniGameHelper.play_sfx_safe("water_splash", -2.0, 0.08)
			MiniGameHelper.play_sfx_safe("cat_happy", -3.5, 0.08)
		"cool_towel":
			MiniGameHelper.play_sfx_safe("bubble_pop", -2.5, 0.08)
			MiniGameHelper.play_sfx_safe("cat_happy", -3.5, 0.08)
		"yuzu_stack":
			MiniGameHelper.play_sfx_safe("bowl_plop", -2.0, 0.08)
			MiniGameHelper.play_sfx_safe("stage_sparkle", -2.0, 0.06)
	AudioManager.vibrate(16)

	var cn_care := "暖汤淋浴" if care_kind == "warm_ladle" else ("凉巾舒缓" if care_kind == "cool_towel" else "稳稳叠柚子")
	if _stage.has_method("trigger_care_fx"):
		_stage.call("trigger_care_fx", target_idx, care_kind, "%s +%d" % [cn_care, gain], from_pos)
	_tip_label.text = "为「%s」完成%s！默契连照 x%d，+%d 小鱼干~" % [str(capy["name"]), cn_care, _streak, gain]

	if _care_done >= PHOTO_UNLOCK_CARES and not _photo_btn.visible:
		_photo_btn.visible = true
		MiniGameHelper.play_sfx_safe("stage_sparkle", -1.5, 0.04)
		_tip_label.text = "三只水豚都超级惬意啦！随时可点「拍纪念合照」圆满收官，或继续多照料冲 3★！"

	_need_spawn_cd = minf(_need_spawn_cd, 0.55)
	_sync_stage()
	_refresh_hud()


func _on_photo_pressed() -> void:
	if not _running or _photo_taking or _care_done < PHOTO_UNLOCK_CARES:
		return
	_photo_taking = true
	_photo_timer = 0.75
	_running = false
	if _stage.has_method("trigger_photo_flash"):
		_stage.call("trigger_photo_flash")
	MiniGameHelper.play_sfx_safe("stage_sparkle", -1.0, 0.03)
	MiniGameHelper.play_sfx_safe("coin_earn", -1.2, 0.04)
	AudioManager.vibrate(26)
	_tip_label.text = "咔嚓！留下了暖呼呼的水豚柚子温泉合照！"
	_sync_stage()


func _sync_stage() -> void:
	if _stage == null:
		return
	_stage.set("capybaras", _capybaras)
	_stage.set("is_running", _running)


func _refresh_hud() -> void:
	_timer_label.text = "⏱ %02ds" % ceili(_time_left)
	_care_label.text = "静谧照料: %d | 柚子: %d | +%d" % [_care_done, _yuzu_distributed, _total_coins]
	_serenity_label.text = "默契连照 x%d" % _streak

	var parts: Array[String] = []
	if _is_vip:
		parts.append("★ VIP 探店：完成 ≥4 次照料并满局/拍合照赢大奖")
	if _is_festival:
		parts.append("海滨鱼干节 · 额外小费")
	if bool(_staff_profile.get("has_staff", false)):
		parts.append(str(_staff_profile.get("summary_tag", "")))
	if parts.is_empty():
		_info_banner.visible = false
	else:
		_info_banner.visible = true
		_info_banner.text = "  |  ".join(parts)


func _finish_shift(is_full_clear: bool) -> void:
	if _is_finished:
		return
	_is_finished = true
	_running = false
	_photo_taking = false
	_sync_stage()

	var res := MiniGameHelper.build_result(_context, _building_id)
	# P1-04：严禁零照料空转完成或保底金币！
	if _care_done > 0:
		var valid_full: bool = is_full_clear and _care_done >= 3
		var stars: int = 3 if (_care_done >= 7 and valid_full) else (2 if (_care_done >= 4 and valid_full) else 1)
		var photo_bonus: int = 45 if (valid_full and _care_done >= PHOTO_UNLOCK_CARES) else 0
		var raw_coins: int = _total_coins + photo_bonus + (_featured_premium if valid_full else 0)
		var tips: Dictionary = MiniGameHelper.compute_bonus_tips(raw_coins, _staff_profile, _is_festival)

		res.completed = true
		res.full_clear = valid_full
		res.stars = stars
		res.staff_tip = int(tips["staff_tip"])
		res.festival_tip = int(tips["festival_tip"])
		res.coins_earned = raw_coins + res.staff_tip + res.festival_tip
		res.fever_duration_sec = FEVER_DURATION if (valid_full and stars >= 2) else (30.0 if valid_full else 0.0)

		if valid_full and stars >= 2 and ResidentManager != null and ResidentManager.species_catalog.has("capybara_onsen") and not ResidentManager.has_collected_species("capybara_onsen"):
			res.rescued_species_id = "capybara_onsen"

		MiniGameHelper.play_sfx_safe("stage_sparkle", -1.2, 0.03)
		MiniGameHelper.play_sfx_safe("coin_earn", -1.0, 0.04)

	MiniGameBridge.finish_minigame(res)
	queue_free()


func _on_back_pressed() -> void:
	if _is_finished:
		return
	MiniGameHelper.play_sfx_safe("ui_click")
	if _photo_taking:
		_finish_shift(true)
		return

	_is_finished = true
	_running = false
	_sync_stage()

	var res := MiniGameHelper.build_result(_context, _building_id)
	# P1-04：中退仅结已完成的照料收入，绝不给 80 保底、不给热潮、不收编水豚
	if _care_done > 0:
		var tips: Dictionary = MiniGameHelper.compute_bonus_tips(_total_coins, _staff_profile, _is_festival)
		res.completed = true
		res.full_clear = false
		res.stars = 1
		res.staff_tip = int(tips["staff_tip"])
		res.festival_tip = int(tips["festival_tip"])
		res.coins_earned = _total_coins + res.staff_tip + res.festival_tip
		res.fever_duration_sec = 0.0

	MiniGameBridge.finish_minigame(res)
	queue_free()
