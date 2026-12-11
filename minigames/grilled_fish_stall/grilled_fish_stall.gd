extends Control

## 炙烤小鱼干摊（快节奏 45 秒出餐 + 猫咪捣蛋整活 + 4 级设备自动化升级树）

enum SlotState { LOCKED, EMPTY, COOK_A, FLIP_READY, COOK_B, READY_PLAIN, READY_SEAWEED, BURNT }

const SHIFT_DURATION: float = 45.0
const COOK_TIME: float = 3.2
const BURN_TIME: float = 6.8

var _context: MiniGameContext
var _shop_level: int = 1
var _time_left: float = SHIFT_DURATION
var _running: bool = false
var _total_coins: int = 0
var _served_count: int = 0
var _combo: int = 0

# 4 格烤架状态
var _slots: Array[Dictionary] = []
var _slot_buttons: Array[Button] = []
var _slot_bars: Array[ProgressBar] = []
var _fish_icon: Texture2D
var _cat_icons: Dictionary = {}

# 3 位排队顾客
var _customers: Array[Dictionary] = []
var _cust_labels: Array[Label] = []
var _cust_avatars: Array[TextureRect] = []
var _cust_bars: Array[ProgressBar] = []
var _spawn_cust_timer: float = 0.8

# 捣蛋事件（奶牛猫推盘子 / 大橘偷吃）
var _mischief_active: bool = false
var _mischief_type: String = ""
var _mischief_timer: float = 0.0
var _next_mischief_cd: float = 8.5

@onready var _status_label: Label = $RootVBox/StatusLabel
@onready var _upgrade_btn: Button = $RootVBox/TopBar/UpgradeBtn
@onready var _back_btn: Button = $RootVBox/TopBar/BackBtn
@onready var _tip_label: Label = $RootVBox/TipLabel
@onready var _mischief_btn: Button = $RootVBox/MischiefBtn
@onready var _put_fish_btn: Button = $RootVBox/BottomBar/PutFishBtn
@onready var _season_btn: Button = $RootVBox/BottomBar/SeasonBtn


func _ready() -> void:
	SafeAreaHelper.apply_to_control($RootVBox, $RootVBox.offset_left, $RootVBox.offset_top, $RootVBox.offset_right, $RootVBox.offset_bottom)
	_back_btn.pressed.connect(_on_back_pressed)
	_upgrade_btn.pressed.connect(_on_upgrade_pressed)
	_mischief_btn.pressed.connect(_on_mischief_tapped)
	_put_fish_btn.pressed.connect(_on_quick_put_fish)
	_season_btn.pressed.connect(_on_season_ready_fish)

	StorybookUI.style_cta_button(_back_btn, "wood", 16)
	StorybookUI.style_cta_button(_upgrade_btn, "gold", 16)
	StorybookUI.style_cta_button(_mischief_btn, "danger", 18)
	_mischief_btn.icon = StorybookUI.load_icon("res://assets/textures/ui/icon_bell_serve.png", 42)
	StorybookUI.style_cta_button(_put_fish_btn, "coral", 18)
	_put_fish_btn.icon = StorybookUI.load_icon("res://assets/textures/ui/icon_fresh_fish.png", 40)
	StorybookUI.style_cta_button(_season_btn, "mint", 18)

	if ResourceLoader.exists("res://assets/textures/food/fish_grilled_gold.png"):
		_fish_icon = load("res://assets/textures/food/fish_grilled_gold.png") as Texture2D

	for sp_id in ["cat_orange", "cat_ragdoll", "cat_calico", "cat_tuxedo", "cat_bsh", "cat_ash"]:
		var p := "res://assets/textures/species/%s.png" % sp_id
		if ResourceLoader.exists(p):
			_cat_icons[sp_id] = load(p) as Texture2D

	for i in range(3):
		var c_box := $RootVBox/CustomerRow.get_child(i)
		var vbox := c_box.get_node("VBox") as VBoxContainer
		var avatar := TextureRect.new()
		avatar.custom_minimum_size = Vector2(72, 64)
		avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		vbox.add_child(avatar)
		vbox.move_child(avatar, 0)
		_cust_avatars.append(avatar)
		_cust_labels.append(c_box.get_node("VBox/OrderLabel"))
		_cust_bars.append(c_box.get_node("VBox/PatienceBar"))

	for i in range(4):
		var g_box := $RootVBox/GrillGrid.get_child(i)
		var btn: Button = g_box.get_node("VBox/SlotBtn")
		var bar: ProgressBar = g_box.get_node("VBox/CookBar")
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		var idx := i
		btn.pressed.connect(func(): _on_slot_pressed(idx))
		_slot_buttons.append(btn)
		_slot_bars.append(bar)


func start_with_context(ctx: MiniGameContext) -> void:
	_context = ctx
	_shop_level = GameManager.get_shop_level("shop_grilled_fish")
	_time_left = SHIFT_DURATION
	_total_coins = 0
	_served_count = 0
	_combo = 0
	_running = true
	_mischief_active = false
	_mischief_btn.visible = false
	_next_mischief_cd = 7.5

	_init_slots()
	_init_customers()
	_refresh_upgrade_button()
	_refresh_hud()
	_tip_label.text = "开摊！点烤架放鱼 → 变金黄点击翻面 → 熟透直接点烤架出餐！"


func _init_slots() -> void:
	_slots.clear()
	var unlocked_count := 2 if _shop_level == 1 else 4
	for i in range(4):
		_slots.append({
			"state": SlotState.EMPTY if i < unlocked_count else SlotState.LOCKED,
			"timer": 0.0,
		})
	_refresh_slots_ui()


func _init_customers() -> void:
	_customers.clear()
	for i in range(3):
		_customers.append({
			"active": false,
			"wants_seaweed": false,
			"name": "",
			"patience": 0.0,
			"max_patience": 18.0,
		})
	_spawn_customer_in_slot(0)
	_spawn_customer_in_slot(1)
	_refresh_customers_ui()


func _process(delta: float) -> void:
	if not _running:
		return

	_time_left -= delta
	if _time_left <= 0.0:
		_time_left = 0.0
		_finish_shift()
		return

	_update_grill(delta)
	_update_customers(delta)
	_update_mischief(delta)
	_refresh_hud()


func _update_grill(delta: float) -> void:
	for i in range(4):
		var s: Dictionary = _slots[i]
		match s["state"]:
			SlotState.COOK_A:
				s["timer"] += delta
				if s["timer"] >= COOK_TIME:
					if _shop_level >= 3:
						# Lv.3 自动翻鱼架！
						s["state"] = SlotState.COOK_B
						s["timer"] = 0.0
						AudioManager.play_sfx("grill_flip", -3.0, 0.08, 0.12)
						_tip_label.text = "自动翻鱼架啪地翻面成功！"
					else:
						s["state"] = SlotState.FLIP_READY
						if _shop_level >= 2:
							AudioManager.play_sfx("mischief_alert", -6.0, 0.05, 0.35)
			SlotState.FLIP_READY:
				s["timer"] += delta
				if s["timer"] >= BURN_TIME:
					s["state"] = SlotState.BURNT
					_combo = 0
					AudioManager.play_sfx("cat_grumpy", -3.0, 0.08, 0.25)
					_tip_label.text = "哎呀！第 %d 格小鱼烤焦冒黑烟了，快点丢掉！" % (i + 1)
			SlotState.COOK_B:
				s["timer"] += delta
				if s["timer"] >= COOK_TIME:
					s["state"] = SlotState.READY_PLAIN
					if _shop_level >= 4:
						# Lv.4 自动装袋出餐帮手猫！
						_try_auto_serve(i)
			SlotState.READY_PLAIN, SlotState.READY_SEAWEED:
				s["timer"] += delta
				if s["timer"] >= BURN_TIME + 1.0:
					s["state"] = SlotState.BURNT
					_combo = 0
					_tip_label.text = "放太久烤糊啦！点一下丢掉重新烤~"
	_refresh_slots_ui()


func _update_customers(delta: float) -> void:
	_spawn_cust_timer -= delta
	if _spawn_cust_timer <= 0.0:
		_spawn_cust_timer = randf_range(2.2, 3.8)
		for i in range(3):
			if not _customers[i]["active"]:
				_spawn_customer_in_slot(i)
				break

	for i in range(3):
		var c: Dictionary = _customers[i]
		if not c["active"]:
			continue
		c["patience"] -= delta
		if c["patience"] <= 0.0:
			c["active"] = false
			_combo = 0
			_tip_label.text = "「%s」等急了喵呜一声走掉了，连击中断！" % c["name"]
	_refresh_customers_ui()


func _update_mischief(delta: float) -> void:
	if _mischief_active:
		_mischief_timer -= delta
		if _mischief_timer <= 0.0:
			_mischief_active = false
			_mischief_btn.visible = false
			_combo = 0
			_tip_label.text = "没拦住！捣蛋小猫得逞跑掉了…"
		else:
			var prefix := "奶牛猫在推盘子! 快点接住" if _mischief_type == "tuxedo" else "大橘探头偷吃! 快点弹脑门"
			_mischief_btn.text = "【捣蛋警报】%s (%.1fs)" % [prefix, _mischief_timer]
	else:
		_next_mischief_cd -= delta
		if _next_mischief_cd <= 0.0:
			_mischief_active = true
			_mischief_type = "tuxedo" if randf() < 0.5 else "orange"
			_mischief_timer = 3.6
			_next_mischief_cd = randf_range(9.5, 13.0)
			_mischief_btn.visible = true
			AudioManager.play_sfx("mischief_alert", -1.5, 0.04)
			Input.vibrate_handheld(25)


func _on_mischief_tapped() -> void:
	if not _mischief_active:
		return
	_mischief_active = false
	_mischief_btn.visible = false
	var bonus := 20 if _mischief_type == "tuxedo" else 15
	_total_coins += bonus
	AudioManager.play_sfx("coin_earn", -1.0, 0.05)
	AudioManager.play_sfx("cat_happy", -3.0, 0.10)
	Input.vibrate_handheld(20)
	if _mischief_type == "tuxedo":
		_tip_label.text = "神反应！稳稳接住奶牛猫推出来的盘子！彩蛋 +%d 小鱼干！" % bonus
	else:
		_tip_label.text = "咚！把偷吃大橘弹了回去！围观群众打赏 +%d 小鱼干！" % bonus


func _on_quick_put_fish() -> void:
	for i in range(4):
		if _slots[i]["state"] == SlotState.EMPTY:
			_start_cooking_slot(i)
			return
	_tip_label.text = "烤架全满啦！先翻面或出餐吧~"


func _on_season_ready_fish() -> void:
	for i in range(4):
		if _slots[i]["state"] == SlotState.READY_PLAIN:
			_slots[i]["state"] = SlotState.READY_SEAWEED
			_slots[i]["timer"] = COOK_TIME
			AudioManager.play_sfx("bowl_plop", -2.5, 0.08)
			Input.vibrate_handheld(15)
			_tip_label.text = "第 %d 格撒上香脆海苔！点击即可出餐！" % (i + 1)
			_refresh_slots_ui()
			return
	_tip_label.text = "目前没有刚烤好的原味熟鱼可以撒海苔~"


func _on_slot_pressed(idx: int) -> void:
	if not _running:
		return
	var s: Dictionary = _slots[idx]
	match s["state"]:
		SlotState.LOCKED:
			_tip_label.text = "升级到 Lv.2（300 小鱼干）即可解锁全部 4 格烤架！"
		SlotState.EMPTY:
			_start_cooking_slot(idx)
		SlotState.COOK_A:
			_tip_label.text = "A 面还没熟透，再烤一下下~"
		SlotState.FLIP_READY:
			s["state"] = SlotState.COOK_B
			s["timer"] = 0.0
			AudioManager.play_sfx("grill_flip", -1.5, 0.08)
			Input.vibrate_handheld(18)
			_tip_label.text = "漂亮翻面！烤完 B 面就能出锅！"
		SlotState.COOK_B:
			_tip_label.text = "B 面正在滋滋冒油，马上就好！"
		SlotState.READY_PLAIN:
			if not _serve_matching_customer(false):
				# 若当前顾客都要海苔，再点一次顺手撒海苔也可以，提示玩家
				_tip_label.text = "当前顾客想吃【海苔烤鱼】！点下方「撒海苔」按钮调味~"
				return
			s["state"] = SlotState.EMPTY
			s["timer"] = 0.0
		SlotState.READY_SEAWEED:
			if not _serve_matching_customer(true):
				_tip_label.text = "当前顾客只要【原味烤鱼】，先留着等下一位海苔控~"
				return
			s["state"] = SlotState.EMPTY
			s["timer"] = 0.0
		SlotState.BURNT:
			s["state"] = SlotState.EMPTY
			s["timer"] = 0.0
			_tip_label.text = "已丢弃焦黑鱼干，烤架空出来了！"
	_refresh_slots_ui()


func _start_cooking_slot(idx: int) -> void:
	_slots[idx]["state"] = SlotState.COOK_A
	_slots[idx]["timer"] = 0.0
	AudioManager.play_sfx("grill_sizzle", -2.5, 0.08, 0.15)
	Input.vibrate_handheld(12)
	_refresh_slots_ui()


func _try_auto_serve(slot_idx: int) -> void:
	if _serve_matching_customer(false):
		_slots[slot_idx]["state"] = SlotState.EMPTY
		_slots[slot_idx]["timer"] = 0.0
	elif _serve_matching_customer(true):
		_slots[slot_idx]["state"] = SlotState.EMPTY
		_slots[slot_idx]["timer"] = 0.0


func _serve_matching_customer(is_seaweed: bool) -> bool:
	var best_idx := -1
	var min_patience := 999.0
	for i in range(3):
		var c: Dictionary = _customers[i]
		if c["active"] and c["wants_seaweed"] == is_seaweed and c["patience"] < min_patience:
			min_patience = c["patience"]
			best_idx = i
	if best_idx == -1:
		return false

	_customers[best_idx]["active"] = false
	_served_count += 1
	_combo += 1
	var reward := (38 if is_seaweed else 30) + mini(_combo * 4, 24)
	_total_coins += reward
	AudioManager.play_sfx("coin_earn", -1.5, 0.06)
	Input.vibrate_handheld(22)
	_tip_label.text = "出餐成功！连击 x%d，+%d 小鱼干！" % [_combo, reward]
	_refresh_customers_ui()
	return true


func _spawn_customer_in_slot(idx: int) -> void:
	var pool: Array[Dictionary] = [
		{"id": "cat_orange", "name": "大橘"},
		{"id": "cat_ragdoll", "name": "布偶"},
		{"id": "cat_calico", "name": "三花"},
		{"id": "cat_tuxedo", "name": "奶牛猫"},
		{"id": "cat_bsh", "name": "英短"},
		{"id": "cat_ash", "name": "美短"},
	]
	var pick: Dictionary = pool[randi() % pool.size()]
	var wants_sw := randf() < 0.45
	_customers[idx] = {
		"active": true,
		"wants_seaweed": wants_sw,
		"species_id": str(pick["id"]),
		"name": str(pick["name"]),
		"patience": 17.0,
		"max_patience": 17.0,
	}


func _on_upgrade_pressed() -> void:
	if GameManager.upgrade_shop("shop_grilled_fish"):
		_shop_level = GameManager.get_shop_level("shop_grilled_fish")
		# 解锁 3、4 号烤架
		if _shop_level >= 2:
			for i in range(4):
				if _slots[i]["state"] == SlotState.LOCKED:
					_slots[i]["state"] = SlotState.EMPTY
		_refresh_upgrade_button()
		_refresh_slots_ui()
		AudioManager.play_sfx("build_place", -1.0, 0.03)
		Input.vibrate_handheld(35)
		_tip_label.text = "升级成功！炙烤小鱼干摊已升至 Lv.%d！" % _shop_level
	else:
		_tip_label.text = "小鱼干不足，先烤几串赚够再来升级吧~"


func _refresh_upgrade_button() -> void:
	var cost := GameManager.get_upgrade_cost("shop_grilled_fish")
	if cost < 0:
		_upgrade_btn.text = "设备已满级 Lv.4"
		_upgrade_btn.disabled = true
		return
	var next_desc := ""
	match _shop_level:
		1: next_desc = "4格烤架"
		2: next_desc = "自动翻鱼"
		3: next_desc = "自动出餐猫"
	_upgrade_btn.text = "升级 Lv.%d (%d): %s" % [_shop_level + 1, cost, next_desc]
	_upgrade_btn.disabled = false


func _refresh_slots_ui() -> void:
	for i in range(4):
		var s: Dictionary = _slots[i]
		var btn := _slot_buttons[i]
		var bar := _slot_bars[i]
		match s["state"]:
			SlotState.LOCKED:
				btn.icon = null
				btn.text = "🔒 Lv.2 解锁"
				bar.value = 0
			SlotState.EMPTY:
				btn.icon = null
				btn.text = "空烤架\n(点击放生鱼)"
				bar.value = 0
			SlotState.COOK_A:
				btn.icon = _fish_icon
				btn.modulate = Color(0.92, 0.96, 1.0, 1.0)
				btn.text = "A 面烤制中..."
				bar.max_value = COOK_TIME
				bar.value = s["timer"]
			SlotState.FLIP_READY:
				btn.icon = _fish_icon
				btn.modulate = Color(1.05, 0.96, 0.78, 1.0)
				btn.text = "金黄! 点击翻面!"
				bar.max_value = BURN_TIME - COOK_TIME
				bar.value = s["timer"] - COOK_TIME
			SlotState.COOK_B:
				btn.icon = _fish_icon
				btn.modulate = Color(1.0, 0.94, 0.85, 1.0)
				btn.text = "B 面滋滋冒油..."
				bar.max_value = COOK_TIME
				bar.value = s["timer"]
			SlotState.READY_PLAIN:
				btn.icon = _fish_icon
				btn.modulate = Color(1.0, 1.0, 0.92, 1.0)
				btn.text = "原味熟透!\n(点此出餐)"
				bar.max_value = BURN_TIME
				bar.value = BURN_TIME
			SlotState.READY_SEAWEED:
				btn.icon = _fish_icon
				btn.modulate = Color(0.86, 1.0, 0.86, 1.0)
				btn.text = "海苔秘制熟透!\n(点此出餐)"
				bar.max_value = BURN_TIME
				bar.value = BURN_TIME
			SlotState.BURNT:
				btn.icon = _fish_icon
				btn.modulate = Color(0.55, 0.50, 0.48, 1.0)
				btn.text = "烤焦冒烟!\n(点击丢弃)"
				bar.value = 0
		if s["state"] == SlotState.LOCKED or s["state"] == SlotState.EMPTY:
			btn.modulate = Color.WHITE


func _refresh_customers_ui() -> void:
	for i in range(3):
		var c: Dictionary = _customers[i]
		if not c["active"]:
			_cust_avatars[i].texture = null
			_cust_labels[i].text = "等待下一只小猫..."
			_cust_bars[i].value = 0
		else:
			var sp_id: String = str(c.get("species_id", "cat_orange"))
			_cust_avatars[i].texture = _cat_icons.get(sp_id) as Texture2D
			var want := "【海苔烤鱼】" if c["wants_seaweed"] else "【原味烤鱼】"
			_cust_labels[i].text = "%s\n%s" % [c["name"], want]
			_cust_bars[i].max_value = c["max_patience"]
			_cust_bars[i].value = c["patience"]


func _refresh_hud() -> void:
	_status_label.text = "炙烤小鱼干摊 Lv.%d  |  倒计时: %02ds\n已出餐: %d  |  连击: x%d  |  本局: +%d" % [
		_shop_level, ceili(_time_left), _served_count, _combo, _total_coins
	]


func _finish_shift() -> void:
	_running = false
	AudioManager.play_sfx("stage_sparkle", -1.0, 0.02)
	var res := MiniGameResult.new()
	res.building_id = "shop_grilled_fish"
	res.completed = true
	res.stars = 3 if _served_count >= 6 else (2 if _served_count >= 3 else 1)
	res.coins_earned = _total_coins
	res.fish_used = mini(maxi(1, _served_count / 2), EconomyManager.fish)
	res.fever_duration_sec = 60.0
	GameManager.show_toast("烤鱼摊收摊！共出餐 %d 份，赚取 +%d 小鱼干，开启 60 秒热潮 x2！" % [_served_count, _total_coins])
	MiniGameBridge.finish_minigame(res)
	queue_free()


func _on_back_pressed() -> void:
	_running = false
	var res := MiniGameResult.new()
	res.building_id = "shop_grilled_fish"
	res.completed = _total_coins > 0
	res.coins_earned = _total_coins
	res.stars = 1 if _total_coins > 0 else 0
	MiniGameBridge.finish_minigame(res)
	queue_free()
