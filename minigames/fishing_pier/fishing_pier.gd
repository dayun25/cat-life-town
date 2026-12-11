extends Control

## 喵喵钓鱼码头完整竖屏小游戏控制器（3 竿循环：抛竿 → 等鱼咬钩 → 舒缓时机拉扯收线 → 丰收图鉴与漂流瓶奇遇）

enum Phase { CAST, CASTING, WAIT, BITE, REEL, CATCH }

const TOTAL_CASTS: int = 3
const CAST_FLIGHT_SEC: float = 0.36
const BITE_WINDOW_SEC: float = 1.8
const CATCH_LOCK_SEC: float = 0.45

const CATCH_TABLE: Array[Dictionary] = [
	{
		"id": "sardine",
		"name": "小银鱼 · 沙丁鱼",
		"rarity": "常见",
		"rarity_color": Color("#4F9A68"),
		"fish": 3,
		"coins": 0,
		"weight": 45,
		"fish_speed": 0.34,
		"flavor": "银光闪闪的鲜活小银鱼，鲜食猫饭馆和烤鱼摊都超喜欢它！",
	},
	{
		"id": "salmon",
		"name": "肥美三文鱼",
		"rarity": "稀有",
		"rarity_color": Color("#D96B4C"),
		"fish": 5,
		"coins": 35,
		"weight": 28,
		"fish_speed": 0.43,
		"flavor": "圆润鲜甜、油脂饱满的三文鱼！布偶猫闻到香味尾巴都在轻轻晃~",
	},
	{
		"id": "tuna",
		"name": "闪亮金枪鱼",
		"rarity": "超稀有",
		"rarity_color": Color("#D4931E"),
		"fish": 7,
		"coins": 60,
		"weight": 15,
		"fish_speed": 0.50,
		"flavor": "运河里的传说级大鱼！整条猫咪主街都在为你的好手气欢呼！",
	},
	{
		"id": "bottle",
		"name": "海边漂流瓶",
		"rarity": "奇遇彩蛋",
		"rarity_color": Color("#468EB8"),
		"fish": 2,
		"coins": 90,
		"weight": 12,
		"fish_speed": 0.30,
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
var _phase: Phase = Phase.CAST
var _catches_done: int = 0
var _total_fish: int = 0
var _total_coins: int = 0
var _catch_badges: Array[String] = []
var _is_finishing: bool = false

# 阶段计时器
var _phase_timer: float = 0.0
var _wait_duration: float = 2.0
var _catch_lock_timer: float = 0.0
var _current_catch: Dictionary = {}
var _current_rumor: String = ""

# 拉扯收线参数（宽松疗愈手感，3~5 秒稳稳收上来）
var _fish_pos: float = 0.58
var _fish_target: float = 0.72
var _fish_dir: float = 1.0
var _fish_retarget_t: float = 1.2
var _zone_center: float = 0.34
var _zone_vel: float = 0.0
var _zone_half_w: float = 0.17
var _reel_progress: float = 0.22
var _reel_vibe_cd: float = 0.0

var _btn_holding: bool = false
var _stage_holding: bool = false
var _last_nudge_msec: int = 0

@onready var _back_btn: Button = $RootVBox/TopBar/BackBtn
@onready var _status_label: Label = $RootVBox/TopBar/StatusLabel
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
	SafeAreaHelper.apply_to_control($RootVBox, 24.0, 28.0, -24.0, -28.0)
	_apply_storybook_styles()
	_back_btn.pressed.connect(_on_back_pressed)
	_action_btn.button_down.connect(_on_action_btn_down)
	_action_btn.button_up.connect(_on_action_btn_up)
	_action_btn.pressed.connect(_on_action_btn_pressed)
	_stage.stage_tapped.connect(_on_stage_tapped)
	_stage.stage_hold_changed.connect(_on_stage_hold_changed)

	# 便于单独在编辑器中试玩场景，也支持主城通过 start_with_context 启动
	if _context == null:
		_begin_session()


func _apply_storybook_styles() -> void:
	# 咬钩惊叹横幅暖金样式
	var bite_sb := StyleBoxFlat.new()
	bite_sb.bg_color = Color("#FFE375")
	bite_sb.border_color = Color("#4A3525")
	bite_sb.set_border_width_all(4)
	bite_sb.set_corner_radius_all(24)
	bite_sb.content_margin_left = 24
	bite_sb.content_margin_right = 24
	bite_sb.content_margin_top = 12
	bite_sb.content_margin_bottom = 12
	_bite_banner.add_theme_stylebox_override("panel", bite_sb)

	# 丰收图鉴卡羊皮纸暖木样式
	var card_sb := StyleBoxFlat.new()
	card_sb.bg_color = Color("#FFF8EC", 0.96)
	card_sb.border_color = Color("#C9976B")
	card_sb.set_border_width_all(5)
	card_sb.set_corner_radius_all(26)
	card_sb.content_margin_left = 28
	card_sb.content_margin_right = 28
	card_sb.content_margin_top = 20
	card_sb.content_margin_bottom = 20
	card_sb.shadow_color = Color(0.29, 0.21, 0.14, 0.20)
	card_sb.shadow_size = 12
	card_sb.shadow_offset = Vector2(0, 6)
	_catch_card.add_theme_stylebox_override("panel", card_sb)


func start_with_context(ctx: MiniGameContext) -> void:
	_context = ctx
	_begin_session()


func _begin_session() -> void:
	_is_finishing = false
	_catches_done = 0
	_total_fish = 0
	_total_coins = 0
	_catch_badges.clear()
	_btn_holding = false
	_stage_holding = false

	_stage.setup_angler(_pick_angler_species_id())
	_enter_cast_phase()


func _pick_angler_species_id() -> String:
	# 优先让钓鱼码头天赋小猫「三花」出场，若未来有自定义默认也能平滑回退
	if ResourceLoader.exists("res://assets/textures/species/cat_calico.png"):
		return "cat_calico"
	if not ResidentManager.residents.is_empty():
		var first_cat: SpeciesData = ResidentManager.residents[0]
		if first_cat != null:
			return first_cat.species_id
	return "cat_calico"


func _process(delta: float) -> void:
	if _is_finishing:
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
	_bite_banner.visible = false
	_reel_hint_label.visible = false
	_catch_card.visible = false
	_stage.set_phase(_stage.VisualPhase.CAST)

	var cast_num := mini(_catches_done + 1, TOTAL_CASTS)
	_action_btn.disabled = false
	_action_btn.text = "抛竿下钩！(第 %d/%d 竿)" % [cast_num, TOTAL_CASTS]
	_tip_label.text = custom_tip if custom_tip != "" else "点击下方按钮或运河水面抛竿，和三花一起悠闲垂钓吧~"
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
	AudioManager.play_sfx("ui_click", -2.5, 0.08)


func _enter_wait_phase() -> void:
	_phase = Phase.WAIT
	_wait_duration = randf_range(1.5, 3.2)
	_phase_timer = _wait_duration
	_stage.set_phase(_stage.VisualPhase.WAIT)
	_stage.trigger_water_landing()
	AudioManager.play_sfx("water_splash", -1.5, 0.06)
	Input.vibrate_handheld(14)

	_action_btn.text = "静静等鱼咬钩..."
	_tip_label.text = "水面泛起涟漪，注意看浮标——一沉下去就立刻点击提竿！"


func _enter_bite_phase() -> void:
	_phase = Phase.BITE
	_phase_timer = BITE_WINDOW_SEC
	_stage.trigger_bite_burst()
	_stage.update_bite_window(1.0)
	_bite_banner.visible = true
	_bite_banner.scale = Vector2(0.75, 0.75)
	var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_bite_banner, "scale", Vector2.ONE, 0.22)

	AudioManager.play_sfx("mischief_alert", -1.0, 0.04)
	Input.vibrate_handheld(25)

	_action_btn.text = "！有鱼咬钩！快提竿！"
	_tip_label.text = "浮标猛地沉下去了！快点按钮或水面把鱼勾住！"


func _on_bite_missed() -> void:
	_bite_banner.visible = false
	_stage.trigger_miss_ripple()
	AudioManager.play_sfx("bubble_pop", -2.0, 0.06)
	_enter_cast_phase("哎呀跑掉了，再抛一次~")


func _hook_fish() -> void:
	if _phase != Phase.BITE:
		return
	_bite_banner.visible = false
	_current_catch = _roll_catch()
	_current_rumor = ""
	if str(_current_catch["id"]) == "bottle":
		_current_rumor = BOTTLE_RUMORS[randi() % BOTTLE_RUMORS.size()]

	_phase = Phase.REEL
	_zone_half_w = 0.17
	_zone_center = 0.36
	_zone_vel = 0.0
	_fish_pos = randf_range(0.46, 0.66)
	_fish_target = randf_range(0.24, 0.78)
	_fish_dir = 1.0 if _fish_target >= _fish_pos else -1.0
	_fish_retarget_t = randf_range(1.0, 1.8)
	_reel_progress = 0.22
	_reel_vibe_cd = 0.0

	_stage.set_phase(_stage.VisualPhase.REEL)
	_stage.update_reel_state(_fish_pos, _zone_center, _zone_half_w, _reel_progress, true, _fish_dir)
	_reel_hint_label.visible = true
	_reel_hint_label.text = "按住向右拉 · 松开向左滑，让绿框套住小金鱼！"

	AudioManager.play_sfx("water_splash", -1.2, 0.08)
	Input.vibrate_handheld(22)

	_action_btn.text = "按住收线！（松开向左滑）"
	_tip_label.text = "稳住节奏~ 按住按钮或水面让绿色框跟着金鱼移动！"


func _update_reel_loop(delta: float) -> void:
	var is_pulling := _btn_holding or _stage_holding
	if _reel_vibe_cd > 0.0:
		_reel_vibe_cd -= delta

	# 1. 舒适顺滑的绿框移动（按住向右，松开向左，不飘不卡）
	if is_pulling:
		_zone_vel = move_toward(_zone_vel, 0.78, 3.6 * delta)
	else:
		_zone_vel = move_toward(_zone_vel, -0.68, 3.2 * delta)
	_zone_center += _zone_vel * delta
	var min_z := _zone_half_w
	var max_z := 1.0 - _zone_half_w
	if _zone_center <= min_z:
		_zone_center = min_z
		_zone_vel = maxf(0.0, _zone_vel)
	elif _zone_center >= max_z:
		_zone_center = max_z
		_zone_vel = minf(0.0, _zone_vel)

	# 2. 小金鱼温和游动（按鱼种略有个性差异，但始终轻松可追）
	_fish_retarget_t -= delta
	if _fish_retarget_t <= 0.0 or absf(_fish_target - _fish_pos) < 0.03:
		_fish_target = randf_range(0.12, 0.88)
		# 确保每次新目标离当前有一定距离，看起来更灵动
		if absf(_fish_target - _fish_pos) < 0.16:
			_fish_target = clampf(_fish_pos + (0.28 if _fish_pos < 0.5 else -0.28), 0.12, 0.88)
		_fish_retarget_t = randf_range(1.15, 2.15)

	var fish_speed := float(_current_catch.get("fish_speed", 0.36))
	var prev_pos := _fish_pos
	_fish_pos = move_toward(_fish_pos, _fish_target, fish_speed * delta)
	if absf(_fish_pos - prev_pos) > 0.0005:
		_fish_dir = 1.0 if _fish_pos > prev_pos else -1.0

	# 3. 判定对齐与进度增长（约 3~5 秒满格，掉进度极温和）
	var aligned := absf(_fish_pos - _zone_center) <= (_zone_half_w + 0.03)
	if aligned:
		_reel_progress = minf(1.0, _reel_progress + 0.255 * delta)
		AudioManager.play_sfx("bubble_pop", -5.5, 0.12, 0.36)
		if _reel_vibe_cd <= 0.0:
			Input.vibrate_handheld(10)
			_reel_vibe_cd = 0.28
	else:
		_reel_progress = maxf(0.06, _reel_progress - 0.045 * delta)

	_stage.update_reel_state(_fish_pos, _zone_center, _zone_half_w, _reel_progress, aligned, _fish_dir)

	var pct := int(round(_reel_progress * 100.0))
	if aligned:
		_reel_hint_label.text = "稳稳套住啦！收线进度 %d%%" % pct
		_reel_hint_label.add_theme_color_override("font_color", Color("#2D7A4D"))
	else:
		_reel_hint_label.text = "按住向右拉 · 松开向左滑（%d%%）" % pct
		_reel_hint_label.add_theme_color_override("font_color", Color("#4A3525"))

	if _reel_progress >= 1.0:
		_complete_catch()


func _complete_catch() -> void:
	_phase = Phase.CATCH
	_btn_holding = false
	_stage_holding = false
	_catch_lock_timer = CATCH_LOCK_SEC
	_reel_hint_label.visible = false

	var c_id: String = str(_current_catch["id"])
	var c_name: String = str(_current_catch["name"])
	var c_rarity: String = str(_current_catch["rarity"])
	var c_col: Color = _current_catch["rarity_color"]
	var gain_fish: int = int(_current_catch["fish"])
	var gain_coins: int = int(_current_catch["coins"])

	_catches_done += 1
	_total_fish += gain_fish
	_total_coins += gain_coins
	_catch_badges.append(_short_badge_for(c_id))

	_stage.show_catch_visual(c_id)
	AudioManager.play_sfx("stage_sparkle", -1.0, 0.04)
	AudioManager.play_sfx("cat_happy", -2.0, 0.06)
	if gain_coins > 0:
		AudioManager.play_sfx("coin_earn", -1.5, 0.05)
	Input.vibrate_handheld(30)

	# 展示丰收图鉴卡
	_catch_rarity_label.text = "【%s】" % c_rarity
	_catch_rarity_label.add_theme_color_override("font_color", c_col)
	_catch_name_label.text = c_name
	if gain_coins > 0:
		_catch_reward_label.text = "+%d 鲜鱼   |   +%d 小鱼干" % [gain_fish, gain_coins]
	else:
		_catch_reward_label.text = "+%d 鲜鱼" % gain_fish

	var flavor_text := _current_rumor if _current_rumor != "" else str(_current_catch["flavor"])
	_catch_flavor_label.text = flavor_text

	_catch_card.visible = true
	_catch_card.modulate = Color(1.0, 1.0, 1.0, 0.0)
	var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_catch_card, "modulate:a", 1.0, 0.24)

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
	AudioManager.play_sfx("ui_click", -2.0, 0.05)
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
	match _phase:
		Phase.BITE:
			_hook_fish()
		Phase.REEL:
			_btn_holding = true
			_nudge_reel()


func _on_action_btn_up() -> void:
	_btn_holding = false


func _on_action_btn_pressed() -> void:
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
			_tip_label.text = "嘘——别吓跑小鱼，等浮标猛地一沉再点击！"
		Phase.BITE:
			_hook_fish()
		Phase.REEL:
			_nudge_reel()
		Phase.CATCH:
			_advance_after_catch()


func _on_stage_hold_changed(holding: bool) -> void:
	_stage_holding = holding


func _roll_catch() -> Dictionary:
	var total_w: int = 0
	for item in CATCH_TABLE:
		total_w += int(item["weight"])
	var roll := randi() % maxi(1, total_w)
	var acc: int = 0
	for item in CATCH_TABLE:
		acc += int(item["weight"])
		if roll < acc:
			return item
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
	_reward_label.text = "鲜鱼 +%d  |  小鱼干 +%d" % [_total_fish, _total_coins]


func _finish_session(full_clear: bool) -> void:
	if _is_finishing:
		return
	_is_finishing = true

	var res := MiniGameResult.new()
	res.building_id = _context.building_id if (_context != null and _context.building_id != "") else "producer_pier"

	if full_clear or _catches_done > 0:
		res.completed = true
		res.fish_earned = _total_fish
		res.coins_earned = _total_coins
		res.stars = 3 if _catches_done >= TOTAL_CASTS else mini(_catches_done, 2)
		res.fever_duration_sec = 60.0 if _catches_done >= TOTAL_CASTS else 0.0

		AudioManager.play_sfx("coin_earn", -1.2, 0.04)
		if res.fever_duration_sec > 0.0:
			if _total_coins > 0:
				GameManager.show_toast("钓鱼满载而归！收获 +%d 鲜鱼、+%d 小鱼干，码头开启 60 秒 2 倍自动产鱼！" % [_total_fish, _total_coins])
			else:
				GameManager.show_toast("钓鱼满载而归！收获 +%d 鲜鱼，码头开启 60 秒 2 倍自动产鱼！" % _total_fish)
		else:
			if _total_coins > 0:
				GameManager.show_toast("提前收竿啦！带回 +%d 鲜鱼、+%d 小鱼干~" % [_total_fish, _total_coins])
			else:
				GameManager.show_toast("提前收竿啦！带回 +%d 鲜鱼~" % _total_fish)
	else:
		res.completed = false
		res.stars = 0

	MiniGameBridge.finish_minigame(res)
	queue_free()


func _on_back_pressed() -> void:
	AudioManager.play_sfx("ui_click")
	_finish_session(_catches_done >= TOTAL_CASTS)
