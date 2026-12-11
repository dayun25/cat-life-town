extends Control

## 汪汪大骨头烧烤摊小游戏（竖屏 1080×1920 适配 · 30 秒炭火控温烤 3 根大骨头）

const SHIFT_DURATION: float = 30.0
const SWEET_MIN: float = 38.0
const SWEET_MAX: float = 72.0
const TOTAL_BONES: int = 3
const MIN_REWARD_COINS: int = 180
const MAX_REWARD_COINS: int = 260
const FEVER_DURATION: float = 60.0

const CUSTOMER_NAMES: Array[String] = ["柯基", "柴犬", "串门大橘"]

var _context: MiniGameContext
var _running: bool = false
var _time_left: float = SHIFT_DURATION
var _elapsed: float = 0.0

var _heat: float = 50.0
var _holding_fan: bool = false
var _bone_progress: Array[float] = [0.0, 0.0, 0.0]
var _bone_done: Array[bool] = [false, false, false]
var _active_bone_idx: int = 0
var _bones_completed: int = 0

var _sweet_time: float = 0.0
var _overheat_time: float = 0.0
var _glaze_bonus_coins: int = 0
var _glaze_cd: float = 0.0
var _cool_cd: float = 0.0
var _earned_preview: int = 0

@onready var _back_btn: Button = $RootVBox/TopBar/BackBtn
@onready var _title_label: Label = $RootVBox/TopBar/TitleLabel
@onready var _timer_label: Label = $RootVBox/StatsRow/TimerLabel
@onready var _bones_label: Label = $RootVBox/StatsRow/BonesLabel
@onready var _heat_zone_label: Label = $RootVBox/StatsRow/HeatZoneLabel
@onready var _stage: Control = $RootVBox/Stage
@onready var _tip_label: Label = $RootVBox/TipLabel
@onready var _fan_btn: Button = $RootVBox/ControlsVBox/FanBellowsBtn
@onready var _glaze_btn: Button = $RootVBox/ControlsVBox/SubRow/GlazeBtn
@onready var _cool_btn: Button = $RootVBox/ControlsVBox/SubRow/CoolFlipBtn


func _ready() -> void:
	SafeAreaHelper.apply_to_control($RootVBox, 24.0, 28.0, -24.0, -28.0)
	_back_btn.pressed.connect(_on_back_pressed)
	_fan_btn.button_down.connect(_on_fan_down)
	_fan_btn.button_up.connect(_on_fan_up)
	_glaze_btn.pressed.connect(_on_glaze_pressed)
	_cool_btn.pressed.connect(_on_cool_pressed)

	StorybookUI.style_cta_button(_back_btn, "wood", 16)
	StorybookUI.style_cta_button(_fan_btn, "coral", 20)
	StorybookUI.style_cta_button(_glaze_btn, "gold", 16)
	StorybookUI.style_cta_button(_cool_btn, "mint", 16)


func start_with_context(ctx: MiniGameContext) -> void:
	_context = ctx
	_running = true
	_time_left = SHIFT_DURATION
	_elapsed = 0.0
	_heat = 50.0
	_holding_fan = false
	_bone_progress = [0.0, 0.0, 0.0]
	_bone_done = [false, false, false]
	_active_bone_idx = 0
	_bones_completed = 0
	_sweet_time = 0.0
	_overheat_time = 0.0
	_glaze_bonus_coins = 0
	_glaze_cd = 0.0
	_cool_cd = 0.0
	_earned_preview = 0

	var lv: int = ctx.building_level if ctx != null else 1
	_title_label.text = "汪汪大骨头烧烤摊 Lv.%d" % lv
	_tip_label.text = "按住/连点「鼓风扇火」把炭火保持在【黄金炭火区】，给柯基、柴犬和串门小猫烤 3 根大骨头！"
	_sync_stage()
	_refresh_hud()


func _process(delta: float) -> void:
	if not _running:
		return

	_elapsed += delta
	_time_left = maxf(0.0, _time_left - delta)
	_glaze_cd = maxf(0.0, _glaze_cd - delta)
	_cool_cd = maxf(0.0, _cool_cd - delta)

	# 炭火物理：自然降温 + 轻微阵风扰动 + 鼓风升温
	var breeze: float = sin(_elapsed * 1.55) * 4.2
	var heat_delta: float = (-16.5 + breeze) * delta
	if _holding_fan:
		heat_delta += 36.5 * delta
	_heat = clampf(_heat + heat_delta, 0.0, 100.0)

	var in_sweet: bool = _heat >= SWEET_MIN and _heat <= SWEET_MAX
	var overheated: bool = _heat > SWEET_MAX

	if in_sweet:
		_sweet_time += delta
	elif overheated:
		_overheat_time += delta

	# 烤制 3 根大骨头（当前聚焦骨头主烤，其余骨头在黄金区顺带预热）
	if _active_bone_idx < TOTAL_BONES:
		var cook_rate: float = 4.2
		if in_sweet:
			cook_rate = 15.5
		elif overheated:
			cook_rate = 9.2
		_bone_progress[_active_bone_idx] = minf(100.0, _bone_progress[_active_bone_idx] + cook_rate * delta)

		if in_sweet:
			for other_i in range(TOTAL_BONES):
				if other_i != _active_bone_idx and not _bone_done[other_i]:
					_bone_progress[other_i] = minf(88.0, _bone_progress[other_i] + 2.4 * delta)

		if _bone_progress[_active_bone_idx] >= 100.0 and not _bone_done[_active_bone_idx]:
			_complete_bone(_active_bone_idx)

	_earned_preview = _compute_current_reward(false)
	_sync_stage()
	_refresh_hud()

	if _bones_completed >= TOTAL_BONES:
		_finish_shift(true)
	elif _time_left <= 0.0:
		_finish_shift(false)


func _complete_bone(idx: int) -> void:
	_bone_done[idx] = true
	_bones_completed += 1
	Input.vibrate_handheld(24)
	if _stage.has_method("trigger_serve_celebration"):
		_stage.call("trigger_serve_celebration", idx)

	var guest: String = CUSTOMER_NAMES[idx] if idx < CUSTOMER_NAMES.size() else "小伙伴"
	match idx:
		0:
			_tip_label.text = "第 1 根金黄大骨头出炉！柯基摇着短尾巴汪呜直夸香！"
		1:
			_tip_label.text = "第 2 根秘制大骨头出炉！柴犬眯眼憨笑不停点头！"
		2:
			_tip_label.text = "3 根大骨头全部烤好啦！串门大橘也吃得呼噜噜~"
		_:
			_tip_label.text = "%s 开心收下烤大骨头！" % guest

	# 切到下一根未完成骨头
	_active_bone_idx = TOTAL_BONES
	for i in range(TOTAL_BONES):
		if not _bone_done[i]:
			_active_bone_idx = i
			break


func _on_fan_down() -> void:
	if not _running:
		return
	_holding_fan = true
	_heat = minf(100.0, _heat + 7.0)
	Input.vibrate_handheld(12)
	if _stage.has_method("trigger_fan_puff"):
		_stage.call("trigger_fan_puff")


func _on_fan_up() -> void:
	_holding_fan = false


func _on_glaze_pressed() -> void:
	if not _running or _glaze_cd > 0.0 or _active_bone_idx >= TOTAL_BONES:
		return
	_glaze_cd = 3.2
	var in_sweet: bool = _heat >= SWEET_MIN and _heat <= SWEET_MAX
	var boost: float = 15.0 if in_sweet else 7.0
	var bonus: int = 12 if in_sweet else 5
	_bone_progress[_active_bone_idx] = minf(100.0, _bone_progress[_active_bone_idx] + boost)
	_glaze_bonus_coins += bonus
	Input.vibrate_handheld(18)
	if _stage.has_method("trigger_glaze_flash"):
		_stage.call("trigger_glaze_flash", _active_bone_idx)
	if in_sweet:
		_tip_label.text = "黄金火候刷上蜂蜜秘制酱！焦香暴涨，额外 +%d 小鱼干！" % bonus
	else:
		_tip_label.text = "刷上一层烤肉酱！保持在黄金炭火区刷酱加成翻倍哦~"
	if _bone_progress[_active_bone_idx] >= 100.0 and not _bone_done[_active_bone_idx]:
		_complete_bone(_active_bone_idx)


func _on_cool_pressed() -> void:
	if not _running or _cool_cd > 0.0:
		return
	_cool_cd = 0.45
	_heat = maxf(0.0, _heat - 15.0)
	Input.vibrate_handheld(14)
	if _stage.has_method("trigger_flip_anim"):
		_stage.call("trigger_flip_anim")
	_tip_label.text = "啪嗒翻面散掉多余热气！炭火降温 -15°"


func _compute_current_reward(is_final: bool) -> int:
	var progress_sum: float = 0.0
	for i in range(TOTAL_BONES):
		progress_sum += _bone_progress[i]
	var progress_ratio: float = clampf(progress_sum / (float(TOTAL_BONES) * 100.0), 0.0, 1.0)
	var sweet_ratio: float = clampf(_sweet_time / maxf(_elapsed, 1.0), 0.0, 1.0)
	var scorch_penalty: int = int(minf(_overheat_time * 3.5, 22.0))
	var raw_coins: int = int(round(135.0 * progress_ratio + 65.0 * sweet_ratio + float(_bones_completed * 18) + float(_glaze_bonus_coins))) - scorch_penalty
	if is_final:
		if _bones_completed >= 1 or progress_ratio >= 0.45:
			return clampi(raw_coins, MIN_REWARD_COINS, MAX_REWARD_COINS)
		return maxi(60, raw_coins)
	return clampi(raw_coins, 0, MAX_REWARD_COINS)


func _sync_stage() -> void:
	_stage.set("heat", _heat)
	_stage.set("bone_progress", _bone_progress)
	_stage.set("bone_done", _bone_done)
	_stage.set("active_bone_idx", _active_bone_idx)
	_stage.set("is_fanning", _holding_fan)


func _refresh_hud() -> void:
	_timer_label.text = "⏱ 倒计时: %02ds" % ceili(_time_left)
	_bones_label.text = "🍖 大骨头: %d/%d  |  预估 +%d" % [_bones_completed, TOTAL_BONES, _earned_preview]

	if _heat < SWEET_MIN:
		_heat_zone_label.text = "火候: 偏小 (快扇风!)"
		_heat_zone_label.add_theme_color_override("font_color", Color("#4B7291"))
	elif _heat <= SWEET_MAX:
		_heat_zone_label.text = "火候: ★ 黄金炭火区 ★"
		_heat_zone_label.add_theme_color_override("font_color", Color("#C97A18"))
	else:
		_heat_zone_label.text = "火候: 🔥 过旺 (点翻面散热!)"
		_heat_zone_label.add_theme_color_override("font_color", Color("#D14228"))

	if _glaze_cd > 0.0:
		_glaze_btn.text = "刷秘制酱 (%.1fs)" % _glaze_cd
		_glaze_btn.disabled = true
	else:
		_glaze_btn.text = "🍯 刷秘制蜂蜜酱"
		_glaze_btn.disabled = false

	_cool_btn.disabled = _cool_cd > 0.0


func _finish_shift(cleared_all: bool) -> void:
	_running = false
	_holding_fan = false
	var coins: int = _compute_current_reward(true)
	var stars: int = 3 if cleared_all else (2 if _bones_completed >= 2 else 1)

	var res := MiniGameResult.new()
	res.building_id = _context.building_id if (_context != null and _context.building_id != "") else "shop_dog_bbq"
	res.completed = true
	res.stars = stars
	res.coins_earned = coins
	res.fever_duration_sec = FEVER_DURATION

	# 烤满 3 根大骨头时，若柴犬尚未入住小镇，香味会吸引柴犬跨区来访入住！
	if cleared_all and ResidentManager.species_catalog.has("dog_shiba") and not _has_resident("dog_shiba"):
		res.rescued_species_id = "dog_shiba"

	GameManager.show_toast("汪汪烧烤摊收摊！烤好 %d 根大骨头，赚取 +%d 小鱼干，开启 60 秒热潮 x2！" % [_bones_completed, coins])
	MiniGameBridge.finish_minigame(res)
	queue_free()


func _on_back_pressed() -> void:
	_running = false
	_holding_fan = false
	var res := MiniGameResult.new()
	res.building_id = _context.building_id if (_context != null and _context.building_id != "") else "shop_dog_bbq"
	res.completed = _bones_completed > 0
	res.coins_earned = _compute_current_reward(false) if _bones_completed > 0 else 0
	res.stars = 1 if _bones_completed > 0 else 0
	res.fever_duration_sec = 30.0 if _bones_completed > 0 else 0.0
	MiniGameBridge.finish_minigame(res)
	queue_free()


func _has_resident(species_id: String) -> bool:
	for r in ResidentManager.residents:
		if r.species_id == species_id:
			return true
	return false
