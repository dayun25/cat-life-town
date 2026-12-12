extends Control

## Week 1 店铺玩法通用可玩原型（验证 主城 ↔ MiniGameBridge ↔ 结算/招猫 完整闭环）
## 第 2~3 周将把 3 家店逐一替换为独立的完整手势玩法场景，主城代码零改动。

var _context: MiniGameContext
var _steps_done: int = 0
var _steps_total: int = 3
var _is_finished: bool = false
var _app_paused: bool = false
var _window_unfocused: bool = false

@onready var _title_label: Label = $Panel/VBox/TitleLabel
@onready var _desc_label: Label = $Panel/VBox/DescLabel
@onready var _progress_bar: ProgressBar = $Panel/VBox/ProgressBar
@onready var _action_btn: Button = $Panel/VBox/ActionButton
@onready var _close_btn: Button = $Panel/VBox/CloseButton


func start_with_context(ctx: MiniGameContext) -> void:
	_context = ctx
	_steps_done = 0
	_is_finished = false
	_title_label.text = "【%s】营业中 (Lv.%d)" % [ctx.building_name, ctx.building_level]

	match ctx.building_id:
		"shop_cat_meal":
			_steps_total = 3
			_desc_label.text = "治愈手作 · 点击体验：切三文鱼 → 拌猫饭 → 摇铃上菜看猫炫饭！"
			_action_btn.text = "1/3 滑动切三文鱼"
		"shop_grooming":
			_steps_total = 3
			_desc_label.text = "ASMR 洗护 · 救助一只脏兮兮流浪猫，洗净后直接入住小镇！"
			_action_btn.text = "1/3 涂香波搓泡泡"
		"shop_grilled_fish":
			_steps_total = 5
			_desc_label.text = "快节奏烤鱼 · 连点翻面出餐并防奶牛猫推盘子！"
			_action_btn.text = "翻面烤小鱼干 (0/5)"
		_:
			_steps_total = 3
			_desc_label.text = "店铺营业测试"
			_action_btn.text = "招待顾客"

	_progress_bar.max_value = _steps_total
	_progress_bar.value = 0


func _ready() -> void:
	_action_btn.pressed.connect(_on_action_pressed)
	_close_btn.pressed.connect(_on_close_pressed)
	MiniGameHelper.style_accessible_button(_action_btn, "coral", 18)
	MiniGameHelper.style_accessible_button(_close_btn, "wood", 16)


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
	if _is_finished or _app_paused or _window_unfocused:
		return
	if event.is_action_pressed("ui_cancel"):
		accept_event()
		_on_close_pressed()


func _on_action_pressed() -> void:
	if _context == null or _is_finished:
		return
	_steps_done += 1
	_progress_bar.value = _steps_done
	MiniGameHelper.play_sfx_safe("ui_click")
	AudioManager.vibrate(20)

	if _steps_done < _steps_total:
		_update_step_button_text()
		return

	_is_finished = true
	var res := MiniGameHelper.build_result(_context, _context.building_id)
	res.completed = true
	res.full_clear = true
	res.stars = 3

	match _context.building_id:
		"shop_cat_meal":
			res.coins_earned = 160
			res.items_used = {"salmon": 1}
			res.fever_duration_sec = 45.0
		"shop_grooming":
			res.coins_earned = 80
			res.rescued_species_id = ResidentManager.pick_next_stray_species_id()
			res.accessory_id = "bell"
		"shop_grilled_fish":
			res.coins_earned = 210
			res.fish_used = mini(2, _context.available_fish)
			res.fever_duration_sec = 45.0
		_:
			res.coins_earned = 100

	MiniGameBridge.finish_minigame(res)
	queue_free()


func _update_step_button_text() -> void:
	match _context.building_id:
		"shop_cat_meal":
			_action_btn.text = "2/3 拌南瓜泥 + 挤猫条" if _steps_done == 1 else "3/3 摇铃上菜!"
		"shop_grooming":
			_action_btn.text = "2/3 花洒冲净泥点" if _steps_done == 1 else "3/3 吹风机吹成蓬松毛球!"
		"shop_grilled_fish":
			_action_btn.text = "翻面烤小鱼干 (%d/%d)" % [_steps_done, _steps_total]


func _on_close_pressed() -> void:
	if _is_finished:
		return
	_is_finished = true
	var res := MiniGameHelper.build_result(_context, _context.building_id if _context else "")
	res.completed = false
	res.full_clear = false
	MiniGameBridge.finish_minigame(res)
	queue_free()
