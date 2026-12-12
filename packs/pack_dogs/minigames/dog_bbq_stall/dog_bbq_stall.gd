extends Control

## 汪汪大骨头烧烤摊小游戏（P1-04/P1-14/P2-02/P2-03/P2-05/P2-06/P3-07/P3-08）
## 玩法重塑：熟度偏好（柯基七分鲜嫩 / 柴犬九分焦香 / 串门大橘八分多汁）+ 节拍刷蜜汁 + 翻面锁汁 + 主动起锅上菜！
## 彻底打破与水豚温泉的双控温撞车，并杜绝零操作自然涨分/保底发奖！

const SHIFT_DURATION: float = 35.0
const TOTAL_BONES: int = 3
const FEVER_DURATION: float = 60.0

const RECIPE_SPECS: Dictionary = {
	"dog_classic_bone": {"name": "经典大骨", "item_id": "bone_prime", "extra_fish": 0, "base_coins": 72},
	"dog_honey_ribs": {"name": "蜜汁肋排", "item_id": "bone_prime", "extra_fish": 0, "base_coins": 96},
	"dog_chicken_skewer": {"name": "炭烤鸡肉串", "item_id": "chicken", "extra_fish": 0, "base_coins": 115},
	"dog_surf_turf": {"name": "海陆骨鱼盘", "item_id": "bone_prime", "extra_fish": 1, "base_coins": 148},
}

const GUEST_TEMPLATES: Array[Dictionary] = [
	{"name": "柯基", "species_id": "dog_corgi", "pref_label": "七分鲜嫩", "target_min": 48.0, "target_max": 72.0},
	{"name": "柴犬", "species_id": "dog_shiba", "pref_label": "九分焦香", "target_min": 72.0, "target_max": 94.0},
	{"name": "串门大橘", "species_id": "cat_orange", "pref_label": "八分多汁", "target_min": 60.0, "target_max": 84.0},
]

var _context: MiniGameContext
var _building_id: String = "shop_dog_bbq"
var _shop_level: int = 1
var _staff_profile: Dictionary = {}
var _is_vip: bool = false
var _is_festival: bool = false
var _vip_persona: Dictionary = {}

var _initial_stock: Dictionary = {}
var _session_fish_used: int = 0
var _session_items_used: Dictionary = {}
var _unlocked_recipe_ids: Array[String] = []
var _featured_recipe_id: String = ""

var _running: bool = false
var _is_finished: bool = false
var _celebrating: bool = false
var _celebrate_timer: float = 0.0
var _time_left: float = SHIFT_DURATION
var _elapsed: float = 0.0

var _heat: float = 22.0
var _holding_fan: bool = false
var _key_fanning: bool = false
var _guests: Array[Dictionary] = []
var _bone_progress: Array[float] = [0.0, 0.0, 0.0]
var _bone_done: Array[bool] = [false, false, false]
var _bone_glaze_layers: Array[int] = [0, 0, 0]
var _bone_flipped: Array[bool] = [false, false, false]
var _active_bone_idx: int = 0
var _bones_completed: int = 0
var _total_stars: int = 0
var _total_coins: int = 0

var _glaze_cd: float = 0.0
var _flip_cd: float = 0.0
var _rhythm_t: float = 0.0
var _app_paused: bool = false
var _window_unfocused: bool = false

@onready var _back_btn: Button = $RootVBox/TopBar/BackBtn
@onready var _title_label: Label = $RootVBox/TopBar/TitleLabel
@onready var _info_banner: Label = $RootVBox/InfoBanner
@onready var _timer_label: Label = $RootVBox/StatsRow/TimerLabel
@onready var _bones_label: Label = $RootVBox/StatsRow/BonesLabel
@onready var _target_label: Label = $RootVBox/StatsRow/TargetLabel
@onready var _stage: Control = $RootVBox/Stage
@onready var _tip_label: Label = $RootVBox/TipLabel
@onready var _fan_btn: Button = $RootVBox/ControlsVBox/MainRow/FanBellowsBtn
@onready var _serve_btn: Button = $RootVBox/ControlsVBox/MainRow/ServeDishBtn
@onready var _glaze_btn: Button = $RootVBox/ControlsVBox/SubRow/GlazeBtn
@onready var _cool_btn: Button = $RootVBox/ControlsVBox/SubRow/CoolFlipBtn


func _ready() -> void:
	SafeAreaHelper.apply_to_control($RootVBox, 20.0, 20.0, -20.0, -20.0)
	_back_btn.pressed.connect(_on_back_pressed)
	_fan_btn.button_down.connect(_on_fan_down)
	_fan_btn.button_up.connect(_on_fan_up)
	_serve_btn.pressed.connect(_on_serve_pressed)
	_glaze_btn.pressed.connect(_on_glaze_pressed)
	_cool_btn.pressed.connect(_on_flip_pressed)

	MiniGameHelper.style_accessible_button(_back_btn, "wood", 16)
	MiniGameHelper.style_accessible_button(_fan_btn, "coral", 18)
	MiniGameHelper.style_accessible_button(_serve_btn, "mint", 18)
	MiniGameHelper.style_accessible_button(_glaze_btn, "gold", 16)
	MiniGameHelper.style_accessible_button(_cool_btn, "cream", 16)

	if _context == null:
		start_with_context(null)


func start_with_context(ctx: MiniGameContext) -> void:
	_context = ctx
	_is_finished = false
	_celebrating = false
	_celebrate_timer = 0.0
	_running = true

	_building_id = MiniGameHelper.resolve_building_id(ctx, "shop_dog_bbq")
	_shop_level = MiniGameHelper.resolve_building_level(ctx, _building_id)
	_staff_profile = MiniGameHelper.resolve_staff_profile(ctx, _building_id)
	_is_vip = MiniGameHelper.is_vip_shift(ctx, _building_id)
	_is_festival = MiniGameHelper.is_festival_shift(ctx)
	_vip_persona = MiniGameHelper.get_vip_persona()

	_initial_stock = MiniGameHelper.read_initial_stock(ctx)
	_session_fish_used = 0
	_session_items_used.clear()
	_refresh_unlocked_recipes()

	_time_left = SHIFT_DURATION
	_elapsed = 0.0
	_heat = 22.0 # P1-04：初始低炭温，不主动扇风则不会自动烤熟
	_holding_fan = false
	_key_fanning = false
	_bone_progress = [0.0, 0.0, 0.0]
	_bone_done = [false, false, false]
	_bone_glaze_layers = [0, 0, 0]
	_bone_flipped = [false, false, false]
	_active_bone_idx = 0
	_bones_completed = 0
	_total_stars = 0
	_total_coins = 0
	_glaze_cd = 0.0
	_flip_cd = 0.0
	_rhythm_t = 0.0

	_build_guests()
	_stage.set("is_festival", _is_festival)
	_title_label.text = "汪汪大骨头烧烤摊 Lv.%d" % _shop_level
	_tip_label.text = "按住「鼓风炙烤」升温烤熟，看金环节拍刷蜜汁，熟度进入绿区后点击「起锅上菜」！"
	_sync_stage()
	_refresh_hud()


func _refresh_unlocked_recipes() -> void:
	_unlocked_recipe_ids.clear()
	for entry in MiniGameHelper.get_unlocked_shop_recipes("shop_dog_bbq"):
		var rid := str(entry.get("id", ""))
		if RECIPE_SPECS.has(rid) and not _unlocked_recipe_ids.has(rid):
			_unlocked_recipe_ids.append(rid)
	if _unlocked_recipe_ids.is_empty():
		_unlocked_recipe_ids.append("dog_classic_bone")
	_featured_recipe_id = MiniGameHelper.get_featured_recipe_id("shop_dog_bbq")


func _build_guests() -> void:
	_guests.clear()
	var forgive_pad: float = clampf((float(_staff_profile.get("forgive_mult", 1.0)) - 1.0) * 18.0, 0.0, 8.0)

	for i in range(TOTAL_BONES):
		var tpl: Dictionary = (GUEST_TEMPLATES[i] as Dictionary).duplicate()
		var rid: String = _pick_recipe_for_slot(i)
		var rspec: Dictionary = RECIPE_SPECS[rid]
		tpl["recipe_id"] = rid
		tpl["recipe_name"] = str(rspec["name"])
		tpl["item_id"] = str(rspec["item_id"])
		tpl["extra_fish"] = int(rspec["extra_fish"])
		tpl["base_coins"] = int(rspec["base_coins"])
		tpl["is_featured"] = (rid == _featured_recipe_id)
		tpl["is_vip"] = (_is_vip and i == 2)
		tpl["target_min"] = maxf(35.0, float(tpl["target_min"]) - forgive_pad * 0.5)
		tpl["target_max"] = minf(96.0, float(tpl["target_max"]) + forgive_pad * 0.5)
		if bool(tpl["is_vip"]):
			tpl["name"] = str(_vip_persona.get("name", "VIP评审"))
			tpl["species_id"] = str(_vip_persona.get("species_id", "dog_shiba"))
		_guests.append(tpl)


func _pick_recipe_for_slot(slot_idx: int) -> String:
	if slot_idx == 2 and not _featured_recipe_id.is_empty() and _unlocked_recipe_ids.has(_featured_recipe_id):
		return _featured_recipe_id
	var idx: int = slot_idx % _unlocked_recipe_ids.size()
	return _unlocked_recipe_ids[idx]


func _is_suspended() -> bool:
	return _app_paused or _window_unfocused


func _clear_transient_inputs() -> void:
	_holding_fan = false
	_key_fanning = false
	MiniGameHelper.cancel_held_buttons(self)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_app_paused = true
			_clear_transient_inputs()
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_window_unfocused = true
			_clear_transient_inputs()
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
	if not _running or _celebrating or not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if ke.keycode == KEY_SPACE:
		if ke.pressed and not ke.echo:
			accept_event()
			_key_fanning = true
			_trigger_fan_burst()
		elif not ke.pressed:
			_key_fanning = false
		return
	if not ke.pressed or ke.echo:
		return
	match ke.keycode:
		KEY_ENTER, KEY_KP_ENTER, KEY_1:
			accept_event()
			_on_serve_pressed()
		KEY_G, KEY_2:
			accept_event()
			_on_glaze_pressed()
		KEY_F, KEY_3:
			accept_event()
			_on_flip_pressed()


func _process(delta: float) -> void:
	if _is_finished or _is_suspended():
		return

	# P2-06：第 3 根大骨头庆祝节拍（0.65s 后自动结算，不再被瞬间 queue_free！）
	if _celebrating:
		_celebrate_timer -= delta
		if _celebrate_timer <= 0.0:
			_finish_shift(true)
		return

	if not _running:
		return

	_elapsed += delta
	_time_left = maxf(0.0, _time_left - delta)
	_glaze_cd = maxf(0.0, _glaze_cd - delta)
	_flip_cd = maxf(0.0, _flip_cd - delta)
	_rhythm_t = fmod(_rhythm_t + delta * 0.85, 1.0)

	# 炭火活力物理：自然降温，不扇风则降到 0；按住鼓风升温炙烤
	var fanning: bool = _holding_fan or _key_fanning
	var heat_delta: float = -18.0 * delta
	if fanning:
		heat_delta += 52.0 * delta
		MiniGameHelper.play_sfx_safe("grill_sizzle", -5.5, 0.10, 0.35)
	_heat = clampf(_heat + heat_delta, 0.0, 100.0)

	# 只有炭火活力 >= 30% 时当前烤串才升温熟化（彻底杜绝零操作自动推进！）
	if _active_bone_idx < TOTAL_BONES and _heat >= 30.0:
		var sear_rate: float = lerpf(7.5, 21.0, (_heat - 30.0) / 70.0)
		_bone_progress[_active_bone_idx] = minf(100.0, _bone_progress[_active_bone_idx] + sear_rate * delta)

	_sync_stage()
	_refresh_hud()

	if _time_left <= 0.0:
		_finish_shift(false)


func _is_glaze_rhythm_sweet() -> bool:
	# 当光环收缩到 0.58..0.88 区间时为黄金刷酱节拍！
	return _rhythm_t >= 0.58 and _rhythm_t <= 0.88


func _trigger_fan_burst() -> void:
	_heat = minf(100.0, _heat + 12.0)
	MiniGameHelper.play_sfx_safe("dryer_wind", -5.0, 0.12, 0.22)
	MiniGameHelper.play_sfx_safe("grill_sizzle", -4.0, 0.08, 0.25)
	AudioManager.vibrate(12)
	if _stage.has_method("trigger_fan_puff"):
		_stage.call("trigger_fan_puff")


func _on_fan_down() -> void:
	if not _running or _celebrating or _is_suspended():
		return
	_holding_fan = true
	_trigger_fan_burst()


func _on_fan_up() -> void:
	_holding_fan = false


func _on_glaze_pressed() -> void:
	if not _running or _celebrating or _glaze_cd > 0.0 or _active_bone_idx >= TOTAL_BONES:
		return
	if _bone_progress[_active_bone_idx] < 15.0:
		_tip_label.text = "先按住「鼓风炙烤」把表面烤热再刷酱更入味哦~"
		MiniGameHelper.play_sfx_safe("ui_click", -3.0, 0.05)
		return
	_glaze_cd = 1.6
	var on_beat: bool = _is_glaze_rhythm_sweet()
	_bone_glaze_layers[_active_bone_idx] = mini(2, _bone_glaze_layers[_active_bone_idx] + 1)
	var boost_p: float = 6.0 if on_beat else 3.0
	_bone_progress[_active_bone_idx] = minf(100.0, _bone_progress[_active_bone_idx] + boost_p)
	MiniGameHelper.play_sfx_safe("bowl_plop", -2.0, 0.08)
	MiniGameHelper.play_sfx_safe("grill_sizzle", -2.5, 0.06)
	AudioManager.vibrate(18)
	if _stage.has_method("trigger_glaze_flash"):
		_stage.call("trigger_glaze_flash", _active_bone_idx, "★ 黄金节拍刷酱!" if on_beat else "刷上秘制蜜汁!")
	if on_beat:
		_tip_label.text = "完美卡点刷蜜汁！焦香油亮，本串小费暴涨~"
	else:
		_tip_label.text = "刷上一层秘制酱（第 %d 层）！等金环收缩亮起时刷加成更高！" % _bone_glaze_layers[_active_bone_idx]


func _on_flip_pressed() -> void:
	if not _running or _celebrating or _flip_cd > 0.0 or _active_bone_idx >= TOTAL_BONES:
		return
	_flip_cd = 0.55
	_heat = maxf(10.0, _heat - 14.0)
	_bone_flipped[_active_bone_idx] = true
	MiniGameHelper.play_sfx_safe("grill_flip", -1.5, 0.08)
	AudioManager.vibrate(14)
	if _stage.has_method("trigger_flip_anim"):
		_stage.call("trigger_flip_anim")
	_tip_label.text = "啪嗒漂亮翻面锁汁！炭火降温 -14%，两面受热更均匀！"


func _on_serve_pressed() -> void:
	if not _running or _celebrating or _active_bone_idx >= TOTAL_BONES:
		return
	var idx: int = _active_bone_idx
	var prog: float = _bone_progress[idx]
	if prog < 20.0:
		_tip_label.text = "肉还是生的呢！先按住「鼓风炙烤」烤到目标熟度区间再起锅~"
		MiniGameHelper.play_sfx_safe("cat_grumpy", -3.0, 0.06)
		return

	var g: Dictionary = _guests[idx]
	# 主料和配鱼一起检查。只有整单有料才记入本局用量，退出时由桥接层一次扣除。
	var req_item := str(g["item_id"])
	var extra_fish := int(g["extra_fish"])
	var missing := ""
	if MiniGameHelper.get_virtual_count(_initial_stock, _session_items_used, _session_fish_used, req_item) < 1:
		missing = InventoryManager.get_item_display_name(req_item)
	elif extra_fish > 0 and MiniGameHelper.get_virtual_count(_initial_stock, _session_items_used, _session_fish_used, "fish_common") < extra_fish:
		missing = "鲜鱼"
	if not missing.is_empty():
		_tip_label.text = "%s不足，无法出餐。回小镇补货吧，已出餐的收入会保留。" % missing
		MiniGameHelper.play_sfx_safe("cat_grumpy", -3.0, 0.06)
		return

	var t_min: float = float(g["target_min"])
	var t_max: float = float(g["target_max"])
	var base: float = float(g["base_coins"]) * (1.0 + 0.12 * float(_shop_level - 1))
	if bool(g.get("is_featured", false)):
		base *= 1.10
	if bool(g.get("is_vip", false)):
		base *= 1.25

	var star_gain: int = 1
	var mult: float = 0.55
	var verdict: String = ""
	if prog >= t_min and prog <= t_max:
		star_gain = 3
		mult = 1.25
		verdict = "★ 完美%s！" % str(g["pref_label"])
	elif prog >= t_min - 14.0 and prog <= t_max + 10.0:
		star_gain = 2
		mult = 0.90
		verdict = "火候不错~"
	else:
		star_gain = 1
		mult = 0.50
		verdict = "烤偏了些…" if prog < t_min else "稍微烤老了…"

	var glaze_bonus: int = _bone_glaze_layers[idx] * 14
	var flip_bonus: int = 10 if _bone_flipped[idx] else 0
	var dish_coins: int = int(round(base * mult)) + glaze_bonus + flip_bonus

	_session_items_used[req_item] = int(_session_items_used.get(req_item, 0)) + 1
	_session_fish_used += extra_fish

	_bone_done[idx] = true
	_bones_completed += 1
	_total_stars += star_gain
	_total_coins += dish_coins

	AudioManager.vibrate(24)
	if star_gain >= 3:
		MiniGameHelper.play_sfx_safe("cat_happy", -1.5, 0.06)
		MiniGameHelper.play_sfx_safe("stage_sparkle", -2.0, 0.04)
		MiniGameHelper.play_sfx_safe("coin_earn", -1.5, 0.05)
	elif star_gain == 2:
		MiniGameHelper.play_sfx_safe("coin_earn", -2.0, 0.06)
	else:
		MiniGameHelper.play_sfx_safe("cat_grumpy", -2.5, 0.06)

	if _stage.has_method("trigger_serve_celebration"):
		_stage.call("trigger_serve_celebration", idx, "%s +%d" % [verdict, dish_coins])
	_tip_label.text = "「%s」收到【%s】：%s +%d 小鱼干！" % [str(g["name"]), str(g["recipe_name"]), verdict, dish_coins]

	_active_bone_idx = TOTAL_BONES
	for i in range(TOTAL_BONES):
		if not _bone_done[i]:
			_active_bone_idx = i
			break

	_sync_stage()
	_refresh_hud()

	if _bones_completed >= TOTAL_BONES:
		# P2-06：留 0.65s 完整播放第 3 根骨头庆祝动效，绝不瞬间消失！
		_celebrating = true
		_celebrate_timer = 0.65
		_holding_fan = false
		_key_fanning = false
		_tip_label.text = "3 份大骨烧烤全部圆满出锅！柯基、柴犬和大橘都在欢呼~"


func _sync_stage() -> void:
	_stage.set("heat", _heat)
	_stage.set("bone_progress", _bone_progress)
	_stage.set("bone_done", _bone_done)
	_stage.set("bone_glaze_layers", _bone_glaze_layers)
	_stage.set("active_bone_idx", _active_bone_idx)
	_stage.set("is_fanning", _holding_fan or _key_fanning)
	_stage.set("glaze_rhythm_good", _is_glaze_rhythm_sweet())
	_stage.set("glaze_rhythm_phase", _rhythm_t)
	_stage.set("guests_info", _guests)


func _refresh_hud() -> void:
	_timer_label.text = "⏱ %02ds" % ceili(_time_left)
	_bones_label.text = "已出餐: %d/%d | +%d" % [_bones_completed, TOTAL_BONES, _total_coins]

	if _active_bone_idx < TOTAL_BONES and _active_bone_idx < _guests.size():
		var g: Dictionary = _guests[_active_bone_idx]
		var cur_p: float = _bone_progress[_active_bone_idx]
		var in_zone: bool = cur_p >= float(g["target_min"]) and cur_p <= float(g["target_max"])
		_target_label.text = "★ 达标快起锅!" if in_zone else "目标:%s (%d%%)" % [str(g["pref_label"]), int(round(cur_p))]
		_target_label.add_theme_color_override("font_color", Color("#1F6E3E") if in_zone else Color("#A85212"))
		_serve_btn.text = "★ 完美起锅!" if in_zone else "起锅上菜 (%d%%)" % int(round(cur_p))
	else:
		_target_label.text = "全部完成!"

	if _glaze_cd > 0.0:
		_glaze_btn.text = "刷蜜汁 (%.1fs)" % _glaze_cd
		_glaze_btn.disabled = true
	else:
		_glaze_btn.text = "★ 黄金节拍刷蜜汁" if _is_glaze_rhythm_sweet() else "节拍刷蜜汁"
		_glaze_btn.disabled = false
	_cool_btn.disabled = _flip_cd > 0.0

	var parts: Array[String] = []
	if _is_vip:
		parts.append("★ VIP 探店：烤满 3 份且 ≥2★ 赢取额外大奖")
	if _is_festival:
		parts.append("海滨鱼干节 · 额外小费")
	if bool(_staff_profile.get("has_staff", false)):
		parts.append(str(_staff_profile.get("summary_tag", "")) + " · 目标熟度放宽")
	if parts.is_empty():
		_info_banner.visible = false
	else:
		_info_banner.visible = true
		_info_banner.text = "  |  ".join(parts)


func _finish_shift(cleared_all: bool) -> void:
	if _is_finished:
		return
	_is_finished = true
	_running = false
	_celebrating = false
	_holding_fan = false
	_key_fanning = false

	var res := MiniGameHelper.build_result(_context, _building_id)
	# P1-04：严禁零出餐空转保底发奖！
	if _bones_completed > 0:
		var avg_stars: int = clampi(int(round(float(_total_stars) / float(_bones_completed))), 1, 3)
		var is_full: bool = cleared_all or _bones_completed >= TOTAL_BONES
		var final_stars: int = avg_stars if is_full else mini(avg_stars, 2)
		var tips: Dictionary = MiniGameHelper.compute_bonus_tips(_total_coins, _staff_profile, _is_festival)

		res.completed = true
		res.full_clear = is_full
		res.stars = final_stars
		res.staff_tip = int(tips["staff_tip"])
		res.festival_tip = int(tips["festival_tip"])
		res.coins_earned = _total_coins + res.staff_tip + res.festival_tip
		res.fish_used = _session_fish_used
		res.items_used = _session_items_used.duplicate(true)
		res.fever_duration_sec = FEVER_DURATION if (is_full and final_stars >= 2) else (30.0 if is_full else 0.0)

		if is_full and final_stars >= 2 and ResidentManager != null and ResidentManager.species_catalog.has("dog_shiba") and not ResidentManager.has_collected_species("dog_shiba"):
			res.rescued_species_id = "dog_shiba"

		MiniGameHelper.play_sfx_safe("stage_sparkle", -1.2, 0.03)
		MiniGameHelper.play_sfx_safe("coin_earn", -1.2, 0.04)

	MiniGameBridge.finish_minigame(res)
	queue_free()


func _on_back_pressed() -> void:
	if _is_finished:
		return
	MiniGameHelper.play_sfx_safe("ui_click")
	if _celebrating:
		_finish_shift(true)
		return

	_is_finished = true
	_running = false
	_holding_fan = false
	_key_fanning = false

	var res := MiniGameHelper.build_result(_context, _building_id)
	if _bones_completed > 0:
		var tips: Dictionary = MiniGameHelper.compute_bonus_tips(_total_coins, _staff_profile, _is_festival)
		res.completed = true
		res.full_clear = false
		res.stars = clampi(int(round(float(_total_stars) / float(_bones_completed))), 1, 2)
		res.staff_tip = int(tips["staff_tip"])
		res.festival_tip = int(tips["festival_tip"])
		res.coins_earned = _total_coins + res.staff_tip + res.festival_tip
		res.fish_used = _session_fish_used
		res.items_used = _session_items_used.duplicate(true)
		res.fever_duration_sec = 0.0

	MiniGameBridge.finish_minigame(res)
	queue_free()
