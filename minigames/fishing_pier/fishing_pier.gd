extends Control

## 喵喵钓鱼码头完整竖屏小游戏控制器
## 升级亮点：
## - P0-07：三文鱼走 items_earned["salmon"] 单独入库，绝不与普通鲜鱼重复记账
## - P1-04/P2-06：零钓获绝不计完成；中退仅结已钓渔获；整局 3 竿满载设 full_clear=true；节庆/VIP 真实演出
## - P1-11：咬钩按住直接衔接进入收线不中断；过滤模拟触屏双触发
## - P2-03：展示并生效已派驻店员的稀有鱼权重/捕获区容错/小费加成
## - P2-05：常见鱼轻松上手、稀有鱼提供可选黄金中心精准挑战 + 餐馆缺料联动提示 + 满仓预警
## - P3-07/P3-08：空格/回车/Esc 全键盘操控 + 高对比度按钮 + 自适应布局

enum Phase { CAST, CASTING, WAIT, BITE, REEL, CATCH }

const TOTAL_CASTS: int = 3
const CAST_FLIGHT_SEC: float = 0.36
const BITE_WINDOW_SEC: float = 1.9
const CATCH_LOCK_SEC: float = 0.40

const CATCH_TABLE: Array[Dictionary] = [
	{
		"id": "sardine",
		"name": "小银鱼 · 沙丁鱼",
		"rarity": "常见",
		"rarity_color": Color("#2E7A4B"),
		"fish": 3,
		"item_id": "",
		"item_qty": 0,
		"coins": 0,
		"weight": 44,
		"fish_speed": 0.31,
		"zone_half_w": 0.19,
		"is_rare": false,
		"flavor": "银光闪闪的鲜活小银鱼，炙烤小鱼干摊最需要它！",
	},
	{
		"id": "salmon",
		"name": "肥美三文鱼",
		"rarity": "稀有",
		"rarity_color": Color("#C24D2C"),
		"fish": 0,
		"item_id": "salmon",
		"item_qty": 1,
		"coins": 35,
		"weight": 28,
		"fish_speed": 0.43,
		"zone_half_w": 0.16,
		"is_rare": true,
		"flavor": "圆润鲜甜、油脂饱满的三文鱼！将单独入库三文鱼格，供鲜食猫饭馆使用~",
	},
	{
		"id": "tuna",
		"name": "闪亮金枪鱼",
		"rarity": "超稀有",
		"rarity_color": Color("#B87414"),
		"fish": 5,
		"item_id": "",
		"item_qty": 0,
		"coins": 75,
		"weight": 15,
		"fish_speed": 0.50,
		"zone_half_w": 0.145,
		"is_rare": true,
		"flavor": "运河里的传说级大鱼！整条猫咪主街都在为你的好手气欢呼！",
	},
	{
		"id": "bottle",
		"name": "海边漂流瓶",
		"rarity": "奇遇彩蛋",
		"rarity_color": Color("#2E7399"),
		"fish": 1,
		"item_id": "",
		"item_qty": 0,
		"coins": 90,
		"weight": 13,
		"fish_speed": 0.28,
		"zone_half_w": 0.20,
		"is_rare": false,
		"flavor": "",
	},
]

const BOTTLE_RUMORS: Array[String] = [
	"瓶里写着：东边断桥后面好像有柯基在晒太阳！",
	"瓶里写着：三花昨晚偷偷把一条小银鱼藏在了猫爬架顶层~",
	"瓶里写着：涨潮的时候，广场鱼形喷泉会吐出亮晶晶的小泡泡！",
	"瓶里写着：烤鱼摊老板说，撒了海苔的小鱼干最受布偶欢迎！",
	"瓶里写着：南方暖流里飘着一只温泉木桶，好像有毛茸茸的大朋友要来做客~",
]

var _context: MiniGameContext
var _building_id: String = "producer_pier"
var _staff_profile: Dictionary = {}
var _is_vip: bool = false
var _is_festival: bool = false
var _initial_stock: Dictionary = {}
var _warehouse_cap: int = 60

var _phase: Phase = Phase.CAST
var _catches_done: int = 0
var _total_fish: int = 0
var _total_coins: int = 0
var _items_earned: Dictionary = {}
var _catch_badges: Array[String] = []
var _is_finishing: bool = false
var _forced_catch_id: String = "" # 供自动化测试或特定事件确定性校验三文鱼入库

# 阶段计时器
var _phase_timer: float = 0.0
var _wait_duration: float = 2.0
var _catch_lock_timer: float = 0.0
var _current_catch: Dictionary = {}
var _current_rumor: String = ""

# 拉扯收线参数
var _fish_pos: float = 0.58
var _fish_target: float = 0.72
var _fish_dir: float = 1.0
var _fish_retarget_t: float = 1.2
var _zone_center: float = 0.34
var _zone_vel: float = 0.0
var _zone_half_w: float = 0.17
var _reel_progress: float = 0.22
var _reel_vibe_cd: float = 0.0
var _perfect_reel_time: float = 0.0
var _reel_elapsed: float = 0.0

var _btn_holding: bool = false
var _stage_holding: bool = false
var _key_holding: bool = false
var _suppress_release_press: bool = false
var _last_nudge_msec: int = 0
var _app_paused: bool = false
var _window_unfocused: bool = false

@onready var _back_btn: Button = $RootVBox/TopBar/BackBtn
@onready var _status_label: Label = $RootVBox/TopBar/StatusLabel
@onready var _info_banner: Label = $RootVBox/InfoBanner
@onready var _cast_badges_label: Label = $RootVBox/HaulRow/CastBadgesLabel
@onready var _reward_label: Label = $RootVBox/HaulRow/RewardLabel
@onready var _stage: Control = $RootVBox/StagePanel/FishingStage
@onready var _bite_banner: PanelContainer = $RootVBox/StagePanel/BiteBanner
@onready var _reel_hint_label: Label = $RootVBox/StagePanel/ReelHintLabel
@onready var _catch_card: PanelContainer = $RootVBox/StagePanel/CatchCard
@onready var _catch_rarity_label: Label = $RootVBox/StagePanel/CatchCard/VBox/RarityLabel
@onready var _catch_name_label: Label = $RootVBox/StagePanel/CatchCard/VBox/NameLabel
@onready var _catch_reward_label: Label = $RootVBox/StagePanel/CatchCard/VBox/RewardLabel
@onready var _catch_flavor_label: Label = $RootVBox/StagePanel/CatchCard/VBox/FlavorLabel
@onready var _tip_label: Label = $RootVBox/TipLabel
@onready var _action_btn: Button = $RootVBox/BottomBar/ActionBtn


func _ready() -> void:
	SafeAreaHelper.apply_to_control($RootVBox, 20.0, 20.0, -20.0, -20.0)
	_apply_storybook_styles()
	_back_btn.pressed.connect(_on_back_pressed)
	_action_btn.button_down.connect(_on_action_btn_down)
	_action_btn.button_up.connect(_on_action_btn_up)
	_action_btn.pressed.connect(_on_action_btn_pressed)
	_stage.stage_tapped.connect(_on_stage_tapped)
	_stage.stage_hold_changed.connect(_on_stage_hold_changed)

	if _context == null:
		_begin_session()


func _apply_storybook_styles() -> void:
	MiniGameHelper.style_accessible_button(_back_btn, "wood", 16)
	MiniGameHelper.style_accessible_button(_action_btn, "coral", 20)

	var bite_sb := StyleBoxFlat.new()
	bite_sb.bg_color = Color("#FFE375")
	bite_sb.border_color = Color("#4A3525")
	bite_sb.set_border_width_all(4)
	bite_sb.set_corner_radius_all(22)
	bite_sb.content_margin_left = 18
	bite_sb.content_margin_right = 18
	bite_sb.content_margin_top = 10
	bite_sb.content_margin_bottom = 10
	_bite_banner.add_theme_stylebox_override("panel", bite_sb)

	var card_sb := StyleBoxFlat.new()
	card_sb.bg_color = Color("#FFF8EC", 0.97)
	card_sb.border_color = Color("#C9976B")
	card_sb.set_border_width_all(4)
	card_sb.set_corner_radius_all(24)
	card_sb.content_margin_left = 20
	card_sb.content_margin_right = 20
	card_sb.content_margin_top = 14
	card_sb.content_margin_bottom = 14
	card_sb.shadow_color = Color(0.29, 0.21, 0.14, 0.20)
	card_sb.shadow_size = 10
	card_sb.shadow_offset = Vector2(0, 5)
	_catch_card.add_theme_stylebox_override("panel", card_sb)


func start_with_context(ctx: MiniGameContext) -> void:
	_context = ctx
	_begin_session()


func _begin_session() -> void:
	_is_finishing = false
	_building_id = MiniGameHelper.resolve_building_id(_context, "producer_pier")
	_staff_profile = MiniGameHelper.resolve_staff_profile(_context, _building_id)
	_is_vip = MiniGameHelper.is_vip_shift(_context, _building_id)
	_is_festival = MiniGameHelper.is_festival_shift(_context)
	_initial_stock = MiniGameHelper.read_initial_stock(_context)
	_warehouse_cap = MiniGameHelper.get_warehouse_capacity()

	_catches_done = 0
	_total_fish = 0
	_total_coins = 0
	_items_earned.clear()
	_catch_badges.clear()
	_btn_holding = false
	_stage_holding = false
	_key_holding = false
	_suppress_release_press = false

	_stage.setup_angler(_pick_angler_species_id())
	if _stage.has_method("set_event_flags"):
		_stage.call("set_event_flags", _is_festival, _is_vip)
	_enter_cast_phase()


func _pick_angler_species_id() -> String:
	var staff_sp: String = str(_staff_profile.get("species_id", ""))
	if not staff_sp.is_empty():
		return staff_sp
	if ResourceLoader.exists("res://assets/textures/species/cat_calico.png"):
		return "cat_calico"
	if ResidentManager != null and not ResidentManager.residents.is_empty():
		var first_cat: SpeciesData = ResidentManager.residents[0]
		if first_cat != null:
			return first_cat.species_id
	return "cat_calico"


func _is_suspended() -> bool:
	return _app_paused or _window_unfocused


func _clear_transient_inputs() -> void:
	var was_btn_down := _btn_holding or (_action_btn != null and _action_btn.button_pressed)
	_btn_holding = false
	_stage_holding = false
	_key_holding = false
	_zone_vel = 0.0
	if was_btn_down:
		_suppress_release_press = true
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
	if _is_finishing or _is_suspended():
		return
	if event.is_action_pressed("ui_cancel"):
		accept_event()
		_on_back_pressed()
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.keycode == KEY_SPACE or ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER:
			if ke.pressed and not ke.echo:
				accept_event()
				_key_holding = true
				match _phase:
					Phase.CAST:
						_start_cast()
					Phase.WAIT:
						_stage.spawn_gentle_ripple()
						_tip_label.text = "水面还很平静，等浮标猛地一沉再提竿哦~"
					Phase.BITE:
						_hook_fish(true)
					Phase.REEL:
						_nudge_reel()
					Phase.CATCH:
						_advance_after_catch()
			elif not ke.pressed:
				_key_holding = false


func _process(delta: float) -> void:
	if _is_finishing or _is_suspended():
		return

	match _phase:
		Phase.CASTING:
			_phase_timer -= delta
			if _phase_timer <= 0.0:
				_enter_wait_phase()
		Phase.WAIT:
			_phase_timer -= delta
			if _phase_timer <= 0.0:
				_enter_bite_phase()
		Phase.BITE:
			_phase_timer -= delta
			_stage.update_bite_window(_phase_timer / BITE_WINDOW_SEC)
			if _phase_timer <= 0.0:
				_on_bite_missed()
		Phase.REEL:
			_update_reel_loop(delta)
		Phase.CATCH:
			if _catch_lock_timer > 0.0:
				_catch_lock_timer = maxf(0.0, _catch_lock_timer - delta)


func _enter_cast_phase(custom_tip: String = "") -> void:
	_phase = Phase.CAST
	_btn_holding = false
	_stage_holding = false
	_key_holding = false
	_bite_banner.visible = false
	_reel_hint_label.visible = false
	_catch_card.visible = false
	_stage.set_phase(_stage.VisualPhase.CAST)

	var cast_num := mini(_catches_done + 1, TOTAL_CASTS)
	_suppress_release_press = false
	_action_btn.disabled = false
	_action_btn.text = "抛竿下钩！(第 %d/%d 竿)" % [cast_num, TOTAL_CASTS]
	MiniGameHelper.style_accessible_button(_action_btn, "coral", 20)
	var angler_name: String = str(_staff_profile.get("name", ""))
	if angler_name.is_empty():
		angler_name = "三花"
	_tip_label.text = custom_tip if custom_tip != "" else "轻点下方按钮或水面抛竿，和%s一起悠闲垂钓吧~" % angler_name
	_refresh_hud()


func _start_cast() -> void:
	if _phase != Phase.CAST:
		return
	_phase = Phase.CASTING
	_phase_timer = CAST_FLIGHT_SEC
	_bite_banner.visible = false
	_catch_card.visible = false
	_reel_hint_label.visible = false
	_action_btn.text = "鱼线飞出中..."
	_tip_label.text = "嗖——浮标划出一道漂亮的弧线！"
	_stage.trigger_cast_animation(CAST_FLIGHT_SEC)
	MiniGameHelper.play_sfx_safe("ui_click", -2.5, 0.08)


func _enter_wait_phase() -> void:
	_phase = Phase.WAIT
	_wait_duration = randf_range(1.4, 2.9)
	_phase_timer = _wait_duration
	_stage.set_phase(_stage.VisualPhase.WAIT)
	_stage.trigger_water_landing()
	MiniGameHelper.play_sfx_safe("water_splash", -1.5, 0.06)
	AudioManager.vibrate(14)

	_action_btn.text = "静静等鱼咬钩..."
	_tip_label.text = "水面泛起涟漪，注意浮标——一沉下去就按住提竿收线！"


func _enter_bite_phase() -> void:
	_phase = Phase.BITE
	_phase_timer = BITE_WINDOW_SEC
	_stage.trigger_bite_burst()
	_stage.update_bite_window(1.0)
	_bite_banner.visible = true
	_bite_banner.pivot_offset = _bite_banner.size * 0.5
	_bite_banner.scale = Vector2(0.82, 0.82)
	var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_bite_banner, "scale", Vector2.ONE, 0.22)

	MiniGameHelper.play_sfx_safe("mischief_alert", -1.0, 0.04)
	AudioManager.vibrate(25)

	_action_btn.text = "！有鱼咬钩！按住提竿收线！"
	MiniGameHelper.style_accessible_button(_action_btn, "gold", 20)
	_tip_label.text = "浮标猛地沉下去了！按住按钮或水面不松手即可收线！"


func _on_bite_missed() -> void:
	_bite_banner.visible = false
	_stage.trigger_miss_ripple()
	MiniGameHelper.play_sfx_safe("bubble_pop", -2.0, 0.06)
	_enter_cast_phase("哎呀跑掉了，再抛一次~")


func _hook_fish(keep_holding: bool = false) -> void:
	if _phase != Phase.BITE:
		return
	_bite_banner.visible = false
	_current_catch = _roll_catch()
	_current_rumor = ""
	if str(_current_catch["id"]) == "bottle":
		_current_rumor = BOTTLE_RUMORS[randi() % BOTTLE_RUMORS.size()]

	_phase = Phase.REEL
	var base_half_w: float = float(_current_catch.get("zone_half_w", 0.17))
	var forgive: float = float(_staff_profile.get("forgive_mult", 1.0))
	_zone_half_w = clampf(base_half_w * minf(1.22, forgive), 0.13, 0.24)
	_zone_center = 0.36
	_zone_vel = 0.0
	_fish_pos = randf_range(0.46, 0.66)
	_fish_target = randf_range(0.24, 0.78)
	_fish_dir = 1.0 if _fish_target >= _fish_pos else -1.0
	_fish_retarget_t = randf_range(1.0, 1.8)
	_reel_progress = 0.22
	_reel_vibe_cd = 0.0
	_perfect_reel_time = 0.0
	_reel_elapsed = 0.0

	var is_rare: bool = bool(_current_catch.get("is_rare", false))
	_stage.set_phase(_stage.VisualPhase.REEL)
	if _stage.has_method("set_reel_is_rare"):
		_stage.call("set_reel_is_rare", is_rare)
	_stage.update_reel_state(_fish_pos, _zone_center, _zone_half_w, _reel_progress, true, _fish_dir)
	_reel_hint_label.visible = true
	if is_rare:
		_reel_hint_label.text = "★ 稀有大鱼！套住中心金标可加速并赢取精准奖金！"
	else:
		_reel_hint_label.text = "按住向右拉 ▶ · 松开向左滑 ◀，稳稳套住小鱼！"

	MiniGameHelper.play_sfx_safe("water_splash", -1.2, 0.08)
	AudioManager.vibrate(22)

	MiniGameHelper.style_accessible_button(_action_btn, "mint", 20)
	_action_btn.text = "按住向右拉 ▶（松开向左滑 ◀）"
	_tip_label.text = "稀有鱼活力十足，尽量对准捕获框正中心！" if is_rare else "轻松拉线~ 按住向右拉、松开向左滑，3 秒轻松上钩！"

	if keep_holding:
		_nudge_reel()


func _update_reel_loop(delta: float) -> void:
	_reel_elapsed += delta
	var is_pulling := _btn_holding or _stage_holding or _key_holding
	if _reel_vibe_cd > 0.0:
		_reel_vibe_cd -= delta

	if is_pulling:
		_zone_vel = move_toward(_zone_vel, 0.80, 3.8 * delta)
	else:
		_zone_vel = move_toward(_zone_vel, -0.70, 3.4 * delta)
	_zone_center += _zone_vel * delta
	var min_z := _zone_half_w
	var max_z := 1.0 - _zone_half_w
	if _zone_center <= min_z:
		_zone_center = min_z
		_zone_vel = maxf(0.0, _zone_vel)
	elif _zone_center >= max_z:
		_zone_center = max_z
		_zone_vel = minf(0.0, _zone_vel)

	_fish_retarget_t -= delta
	if _fish_retarget_t <= 0.0 or absf(_fish_target - _fish_pos) < 0.03:
		_fish_target = randf_range(0.12, 0.88)
		if absf(_fish_target - _fish_pos) < 0.16:
			_fish_target = clampf(_fish_pos + (0.28 if _fish_pos < 0.5 else -0.28), 0.12, 0.88)
		_fish_retarget_t = randf_range(1.05, 2.0)

	var fish_speed := float(_current_catch.get("fish_speed", 0.36))
	var prev_pos := _fish_pos
	_fish_pos = move_toward(_fish_pos, _fish_target, fish_speed * delta)
	if absf(_fish_pos - prev_pos) > 0.0005:
		_fish_dir = 1.0 if _fish_pos > prev_pos else -1.0

	var is_rare: bool = bool(_current_catch.get("is_rare", false))
	var dist: float = absf(_fish_pos - _zone_center)
	var aligned: bool = dist <= (_zone_half_w + 0.025)
	var bullseye: bool = is_rare and dist <= (_zone_half_w * 0.42)

	if aligned:
		var fill_rate: float = 0.295 if not is_rare else (0.31 if bullseye else 0.23)
		_reel_progress = minf(1.0, _reel_progress + fill_rate * delta)
		if bullseye:
			_perfect_reel_time += delta
		MiniGameHelper.play_sfx_safe("bubble_pop", -5.5, 0.12, 0.36)
		if _reel_vibe_cd <= 0.0:
			AudioManager.vibrate(10)
			_reel_vibe_cd = 0.28
	else:
		_reel_progress = maxf(0.06, _reel_progress - 0.042 * delta)

	_stage.update_reel_state(_fish_pos, _zone_center, _zone_half_w, _reel_progress, aligned, _fish_dir)

	var pct := int(round(_reel_progress * 100.0))
	if bullseye:
		_reel_hint_label.text = "★ 黄金精准锁定！收线加速 %d%%" % pct
		_reel_hint_label.add_theme_color_override("font_color", Color("#9E5A08"))
	elif aligned:
		_reel_hint_label.text = "✓ 稳稳套住啦！收线进度 %d%%" % pct
		_reel_hint_label.add_theme_color_override("font_color", Color("#1F6E3E"))
	else:
		_reel_hint_label.text = "◀ 按住向右拉 · 松开向左滑 ▶（%d%%）" % pct
		_reel_hint_label.add_theme_color_override("font_color", Color("#4A3525"))

	if _reel_progress >= 1.0:
		_complete_catch()


func _complete_catch() -> void:
	_phase = Phase.CATCH
	_suppress_release_press = _btn_holding
	_btn_holding = false
	_stage_holding = false
	_key_holding = false
	_catch_lock_timer = CATCH_LOCK_SEC
	_reel_hint_label.visible = false

	var c_id: String = str(_current_catch["id"])
	var c_name: String = str(_current_catch["name"])
	var c_rarity: String = str(_current_catch["rarity"])
	var c_col: Color = _current_catch["rarity_color"]
	var gain_fish: int = int(_current_catch.get("fish", 0))
	var gain_item_id: String = str(_current_catch.get("item_id", ""))
	var gain_item_qty: int = int(_current_catch.get("item_qty", 0))
	var gain_coins: int = int(_current_catch.get("coins", 0))
	var is_rare: bool = bool(_current_catch.get("is_rare", false))

	# 稀有鱼精准黄金区挑战奖励（可选技巧加分，P2-05）
	var precision_bonus: int = 0
	if is_rare and _reel_elapsed > 0.2 and (_perfect_reel_time / _reel_elapsed) >= 0.35:
		precision_bonus = 20
		gain_coins += precision_bonus

	_catches_done += 1
	if gain_fish > 0:
		_total_fish += gain_fish
	if not gain_item_id.is_empty() and gain_item_qty > 0:
		_items_earned[gain_item_id] = int(_items_earned.get(gain_item_id, 0)) + gain_item_qty
	_total_coins += gain_coins
	_catch_badges.append(_short_badge_for(c_id))

	_stage.show_catch_visual(c_id)
	MiniGameHelper.play_sfx_safe("stage_sparkle", -1.0, 0.04)
	MiniGameHelper.play_sfx_safe("cat_happy", -2.0, 0.06)
	if gain_coins > 0:
		MiniGameHelper.play_sfx_safe("coin_earn", -1.5, 0.05)
	AudioManager.vibrate(30)

	# 展示丰收图鉴卡（清晰区分鲜鱼与单独入库三文鱼）
	_catch_rarity_label.text = "【%s】" % c_rarity
	_catch_rarity_label.add_theme_color_override("font_color", c_col)
	_catch_name_label.text = c_name
	var reward_parts: Array[String] = []
	if gain_fish > 0:
		reward_parts.append("+%d 鲜小鱼" % gain_fish)
	if gain_item_id == "salmon" and gain_item_qty > 0:
		reward_parts.append("+%d 肥美三文鱼(独立入库)" % gain_item_qty)
	if gain_coins > 0:
		var coin_txt := "+%d 小鱼干" % gain_coins
		if precision_bonus > 0:
			coin_txt += " (含精准+%d)" % precision_bonus
		reward_parts.append(coin_txt)
	_catch_reward_label.text = "  |  ".join(reward_parts)

	var flavor_text := _current_rumor if _current_rumor != "" else str(_current_catch["flavor"])
	_catch_flavor_label.text = flavor_text

	_catch_card.visible = true
	_catch_card.modulate = Color(1.0, 1.0, 1.0, 0.0)
	var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_catch_card, "modulate:a", 1.0, 0.24)

	MiniGameHelper.style_accessible_button(_action_btn, "gold" if _catches_done >= TOTAL_CASTS else "coral", 20)
	if _catches_done >= TOTAL_CASTS:
		_action_btn.text = "满载而归！回小镇结算"
		_tip_label.text = "太棒啦！3 竿全部丰收，回小镇开启码头 60 秒 2 倍自动产鱼热潮！"
	else:
		_action_btn.text = "收进鱼篓 · 下一竿 (%d/%d)" % [_catches_done + 1, TOTAL_CASTS]
		_tip_label.text = "好耶！钓到「%s」啦！点击继续下一竿~" % c_name

	_refresh_hud()


func _advance_after_catch() -> void:
	if _phase != Phase.CATCH or _catch_lock_timer > 0.0:
		return
	MiniGameHelper.play_sfx_safe("ui_click", -2.0, 0.05)
	if _catches_done >= TOTAL_CASTS:
		_finish_session(true)
	else:
		_enter_cast_phase()


func _nudge_reel() -> void:
	if _phase != Phase.REEL:
		return
	var now_ms := Time.get_ticks_msec()
	if now_ms - _last_nudge_msec < 80:
		return
	_last_nudge_msec = now_ms
	_zone_center = clampf(_zone_center + 0.045, _zone_half_w, 1.0 - _zone_half_w)
	_zone_vel = maxf(_zone_vel, 0.35)


func _on_action_btn_down() -> void:
	if _is_suspended():
		return
	_suppress_release_press = false
	match _phase:
		Phase.BITE:
			# P1-11：咬钩瞬间按住按钮直接同步进入按住收线态，不会中断
			_btn_holding = true
			_hook_fish(true)
		Phase.REEL:
			_btn_holding = true
			_nudge_reel()


func _on_action_btn_up() -> void:
	_btn_holding = false
	_suppress_release_press = false


func _on_action_btn_pressed() -> void:
	if _is_suspended():
		return
	if _suppress_release_press:
		_suppress_release_press = false
		return
	match _phase:
		Phase.CAST:
			_start_cast()
		Phase.WAIT:
			_stage.spawn_gentle_ripple()
			_tip_label.text = "水面还很平静，等浮标沉下去再提竿哦~"
		Phase.CATCH:
			_advance_after_catch()


func _on_stage_tapped() -> void:
	match _phase:
		Phase.CAST:
			_start_cast()
		Phase.WAIT:
			_stage.spawn_gentle_ripple()
			_tip_label.text = "嘘——别吓跑小鱼，等浮标猛地一沉再按住提竿！"
		Phase.BITE:
			_stage_holding = true
			_hook_fish(true)
		Phase.REEL:
			_nudge_reel()
		Phase.CATCH:
			_advance_after_catch()


func _on_stage_hold_changed(holding: bool) -> void:
	_stage_holding = holding


func _roll_catch() -> Dictionary:
	if not _forced_catch_id.is_empty():
		for item in CATCH_TABLE:
			if str(item["id"]) == _forced_catch_id:
				return item

	var rare_bonus: int = int(_staff_profile.get("rare_weight_bonus", 0))
	if _is_festival:
		rare_bonus += 8
	var lv: int = MiniGameHelper.resolve_building_level(_context, _building_id)
	rare_bonus += maxi(0, lv - 1) * 4

	var weighted: Array[Dictionary] = []
	var total_w: int = 0
	for item in CATCH_TABLE:
		var w: int = int(item["weight"])
		if bool(item.get("is_rare", false)):
			w += rare_bonus
		weighted.append({"item": item, "w": w})
		total_w += w

	var roll := randi() % maxi(1, total_w)
	var acc: int = 0
	for entry in weighted:
		acc += int(entry["w"])
		if roll < acc:
			return entry["item"] as Dictionary
	return CATCH_TABLE[0]


func _short_badge_for(catch_id: String) -> String:
	match catch_id:
		"sardine": return "银鱼"
		"salmon": return "三文鱼"
		"tuna": return "金枪鱼"
		"bottle": return "漂流瓶"
		_: return "鲜鱼"


func _refresh_hud() -> void:
	var cast_display := mini(_catches_done + 1, TOTAL_CASTS) if _phase != Phase.CATCH else mini(_catches_done, TOTAL_CASTS)
	_status_label.text = "喵喵钓鱼码头  |  第 %d/%d 竿" % [maxi(1, cast_display), TOTAL_CASTS]

	var slots: PackedStringArray = PackedStringArray()
	for i in range(TOTAL_CASTS):
		if i < _catch_badges.size():
			slots.append("★" + _catch_badges[i])
		else:
			slots.append("○")
	_cast_badges_label.text = "鱼篓: %s" % "  ".join(slots)
	var salmon_cnt: int = int(_items_earned.get("salmon", 0))
	_reward_label.text = "鲜鱼 +%d | 三文鱼 +%d | 鱼干 +%d" % [_total_fish, salmon_cnt, _total_coins]

	# 顶部信息横幅：满仓预警 / 餐馆需求 / 店员增益 / 节庆
	var banner_parts: Array[String] = []
	var cur_fish: int = int(_initial_stock.get("fish_common", 0)) + _total_fish
	var cur_salmon: int = int(_initial_stock.get("salmon", 0)) + salmon_cnt
	if cur_fish >= _warehouse_cap or cur_salmon >= _warehouse_cap:
		banner_parts.append("⚠ 仓库水产已满(%d/%d)，超出部分无法入库" % [maxi(cur_fish, cur_salmon), _warehouse_cap])
	elif cur_fish >= _warehouse_cap - 5:
		banner_parts.append("⚠ 鲜鱼即将满仓(%d/%d)" % [cur_fish, _warehouse_cap])
	elif cur_salmon <= 2:
		banner_parts.append("餐馆需求：猫饭馆急需三文鱼(余%d)" % cur_salmon)

	if _is_festival:
		banner_parts.append("海滨鱼干节 · 稀有鱼率提升 & 额外小费")
	if bool(_staff_profile.get("has_staff", false)):
		banner_parts.append(str(_staff_profile.get("summary_tag", "")))

	if banner_parts.is_empty():
		_info_banner.visible = false
	else:
		_info_banner.visible = true
		_info_banner.text = "  |  ".join(banner_parts)


func _finish_session(is_full_clear: bool) -> void:
	if _is_finishing:
		return
	_is_finishing = true

	var res := MiniGameHelper.build_result(_context, _building_id)
	var valid_full: bool = is_full_clear and _catches_done >= TOTAL_CASTS

	if _catches_done > 0:
		var tips: Dictionary = MiniGameHelper.compute_bonus_tips(_total_coins, _staff_profile, _is_festival)
		var staff_tip: int = int(tips["staff_tip"])
		var fest_tip: int = int(tips["festival_tip"])

		res.completed = true
		res.full_clear = valid_full
		res.fish_earned = _total_fish
		res.items_earned = _items_earned.duplicate(true)
		res.staff_tip = staff_tip
		res.festival_tip = fest_tip
		res.coins_earned = _total_coins + staff_tip + fest_tip
		res.stars = 3 if valid_full else mini(_catches_done, 2)
		res.fever_duration_sec = 60.0 if valid_full else 0.0
		MiniGameHelper.play_sfx_safe("coin_earn", -1.2, 0.04)
	else:
		res.completed = false
		res.full_clear = false
		res.stars = 0

	MiniGameBridge.finish_minigame(res)
	queue_free()


func _on_back_pressed() -> void:
	if _is_finishing:
		return
	MiniGameHelper.play_sfx_safe("ui_click")
	_finish_session(_catches_done >= TOTAL_CASTS)
