extends Control

## 炙烤小鱼干摊（快节奏 45 秒手动炭烤 + 菜谱驱动订单 + 真实虚拟库存 + 手绘烤炉舞台）
## 整改要点：
## - P1-04：彻底禁止零出餐空转保底！超时且出餐=0 时 completed=false、full_clear=false、零扣料零收益；中退按实结单与实耗料结算
## - P1-11：捣蛋按钮固定在 StagePanel 顶层浮层，绝不挤压烤架网格；撒海苔/刷蜜柚酱不重置焦糊计时；原味鱼绝不匹配海苔订单；移除 Lv.3-4 自动托管
## - P2-02：根据 RecipeManager & RecipeCatalog 注入已解锁菜谱（原味 / 海苔 / 蜂蜜柚子 / 黄金三文鱼）与真实原料消耗，缺料支持点顾客免费换单
## - P2-03：店员延长顾客耐心、放慢烤焦并提供小费加成
## - P2-05：Lv.1→Lv.4 改为扩炉位（2→3→4）+ 高连击倍率 + 秘制炙烤火候加成，搭配手绘火焰/烟雾/翻面舞台
## - P2-06：VIP 探店真实生成金冠 VIP 评审顾客；海滨鱼干节展示灯笼与节日小费；不发重复结算 Toast
## - P3-07/P3-08：1-4 烤位、Q/W/E/R/F/空格/Esc 全键盘操控 + 高对比度按钮 + 自适应布局

enum SlotState { LOCKED, EMPTY, COOK_A, FLIP_READY, COOK_B, READY_PLAIN, READY_SEASONED, BURNT }

const SHIFT_DURATION: float = 45.0
const BASE_COOK_TIME: float = 3.0
const BASE_FLIP_BURN_WINDOW: float = 4.2
const BASE_READY_BURN_WINDOW: float = 5.2

const RECIPE_SPECS: Dictionary = {
	"grill_classic_dried": {
		"label": "原味烤鱼",
		"fish_kind": "fish_common",
		"seasoning": "plain",
		"extra_item": "",
		"base_coins": 36,
	},
	"grill_seaweed_secret": {
		"label": "海苔烤鱼",
		"fish_kind": "fish_common",
		"seasoning": "seaweed",
		"extra_item": "",
		"base_coins": 50,
	},
	"grill_honey_yuzu": {
		"label": "蜜柚烤鱼串",
		"fish_kind": "fish_common",
		"seasoning": "honey_yuzu",
		"extra_item": "pumpkin",
		"base_coins": 68,
	},
	"grill_golden_salmon": {
		"label": "黄金三文鱼脆",
		"fish_kind": "salmon",
		"seasoning": "salmon_gold",
		"extra_item": "",
		"base_coins": 96,
	},
}

var _context: MiniGameContext
var _building_id: String = "shop_grilled_fish"
var _shop_level: int = 1
var _staff_profile: Dictionary = {}
var _is_vip: bool = false
var _is_festival: bool = false
var _vip_persona: Dictionary = {}
var _vip_spawned: bool = false

var _unlocked_recipe_ids: Array[String] = []
var _featured_recipe_id: String = ""
var _initial_stock: Dictionary = {}
var _session_fish_used: int = 0
var _session_items_used: Dictionary = {}

var _time_left: float = SHIFT_DURATION
var _running: bool = false
var _is_finished: bool = false
var _total_coins: int = 0
var _mischief_bonus_coins: int = 0
var _served_count: int = 0
var _combo: int = 0

var _slots: Array[Dictionary] = []
var _customers: Array[Dictionary] = []
var _spawn_cust_timer: float = 0.8

# 捣蛋事件（浮层，绝不挤压布局）
var _mischief_active: bool = false
var _mischief_type: String = ""
var _mischief_timer: float = 0.0
var _next_mischief_cd: float = 8.5
var _app_paused: bool = false
var _window_unfocused: bool = false

@onready var _status_label: Label = $RootVBox/TopBar/StatusLabel
@onready var _info_banner: Label = $RootVBox/InfoBanner
@onready var _back_btn: Button = $RootVBox/TopBar/BackBtn
@onready var _stage: Control = $RootVBox/StagePanel/GrilledFishStage
@onready var _mischief_btn: Button = $RootVBox/StagePanel/MischiefOverlay/MischiefBtn
@onready var _tip_label: Label = $RootVBox/TipLabel
@onready var _put_fish_btn: Button = $RootVBox/BottomBar/PutFishBtn
@onready var _season_btn: Button = $RootVBox/BottomBar/SeasonBtn
@onready var _honey_btn: Button = $RootVBox/BottomBar/HoneyBtn
@onready var _salmon_btn: Button = $RootVBox/BottomBar/SalmonGrillBtn


func _ready() -> void:
	SafeAreaHelper.apply_to_control($RootVBox, 20.0, 20.0, -20.0, -20.0)
	_back_btn.pressed.connect(_on_back_pressed)
	_mischief_btn.pressed.connect(_on_mischief_tapped)
	_put_fish_btn.pressed.connect(_on_quick_put_fish)
	_season_btn.pressed.connect(_on_season_seaweed)
	_honey_btn.pressed.connect(_on_season_honey_yuzu)
	_salmon_btn.pressed.connect(_on_quick_put_salmon)
	_stage.slot_clicked.connect(_on_slot_pressed)
	_stage.customer_clicked.connect(_on_customer_clicked)

	MiniGameHelper.style_accessible_button(_back_btn, "wood", 16)
	MiniGameHelper.style_accessible_button(_mischief_btn, "danger", 18)
	_mischief_btn.icon = StorybookUI.load_icon("res://assets/textures/ui/icon_bell_serve.png", 38)
	MiniGameHelper.style_accessible_button(_put_fish_btn, "coral", 18)
	_put_fish_btn.icon = StorybookUI.load_icon("res://assets/textures/ui/icon_fresh_fish.png", 34)
	MiniGameHelper.style_accessible_button(_season_btn, "mint", 18)
	MiniGameHelper.style_accessible_button(_honey_btn, "gold", 18)
	MiniGameHelper.style_accessible_button(_salmon_btn, "coral", 18)
	_salmon_btn.icon = StorybookUI.load_icon("res://assets/textures/food/food_salmon.png", 34)

	if _context == null:
		start_with_context(null)


func start_with_context(ctx: MiniGameContext) -> void:
	_context = ctx
	_is_finished = false
	_building_id = MiniGameHelper.resolve_building_id(ctx, "shop_grilled_fish")
	_shop_level = MiniGameHelper.resolve_building_level(ctx, _building_id)
	_staff_profile = MiniGameHelper.resolve_staff_profile(ctx, _building_id)
	_is_vip = MiniGameHelper.is_vip_shift(ctx, _building_id)
	_is_festival = MiniGameHelper.is_festival_shift(ctx)
	_vip_persona = MiniGameHelper.get_vip_persona()
	_vip_spawned = false

	_initial_stock = MiniGameHelper.read_initial_stock(ctx)
	_session_fish_used = 0
	_session_items_used.clear()
	_refresh_unlocked_recipes()

	_time_left = SHIFT_DURATION
	_total_coins = 0
	_mischief_bonus_coins = 0
	_served_count = 0
	_combo = 0
	_running = true
	_mischief_active = false
	_mischief_btn.visible = false
	_next_mischief_cd = 8.0

	_stage.set("is_festival", _is_festival)
	_stage.set("is_vip", _is_vip)
	_stage.set("shop_level", _shop_level)

	_init_slots()
	_init_customers()
	_refresh_bottom_buttons()
	_sync_stage()
	_refresh_hud()
	_tip_label.text = _build_opening_tip()


func _refresh_unlocked_recipes() -> void:
	_unlocked_recipe_ids.clear()
	var list: Array[Dictionary] = MiniGameHelper.get_unlocked_shop_recipes("shop_grilled_fish")
	for entry in list:
		var rid: String = str(entry.get("id", ""))
		if RECIPE_SPECS.has(rid) and not _unlocked_recipe_ids.has(rid):
			_unlocked_recipe_ids.append(rid)
	if _unlocked_recipe_ids.is_empty():
		_unlocked_recipe_ids.append("grill_classic_dried")
	_featured_recipe_id = MiniGameHelper.get_featured_recipe_id("shop_grilled_fish")


func _build_opening_tip() -> String:
	if _is_vip:
		return "VIP 评审「%s」亲临烤鱼摊！完整营业并拿 ≥2★ 即可赢取 VIP 额外大奖！" % str(_vip_persona.get("name", "VIP评审"))
	return "开摊！点空烤网放鱼 → 金黄点烤网翻面 → 按需调味后点烤网出餐！"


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
	if not _running or not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	match ke.keycode:
		KEY_1:
			accept_event()
			_on_slot_pressed(0)
		KEY_2:
			accept_event()
			_on_slot_pressed(1)
		KEY_3:
			accept_event()
			_on_slot_pressed(2)
		KEY_4:
			accept_event()
			_on_slot_pressed(3)
		KEY_Q, KEY_SPACE:
			accept_event()
			_on_quick_put_fish()
		KEY_W:
			if _season_btn.visible:
				accept_event()
				_on_season_seaweed()
		KEY_E:
			if _honey_btn.visible:
				accept_event()
				_on_season_honey_yuzu()
		KEY_R:
			if _salmon_btn.visible:
				accept_event()
				_on_quick_put_salmon()
		KEY_F:
			if _mischief_active:
				accept_event()
				_on_mischief_tapped()


func _get_unlocked_slot_count() -> int:
	if _shop_level >= 3:
		return 4
	if _shop_level == 2:
		return 3
	return 2


func _get_cook_time() -> float:
	var spd: float = 1.0 + (0.10 if _shop_level >= 2 else 0.0) + float(_staff_profile.get("speed_bonus", 0.0))
	return maxf(1.8, BASE_COOK_TIME / spd)


func _get_flip_burn_window() -> float:
	var mult: float = float(_staff_profile.get("forgive_mult", 1.0))
	if _shop_level >= 2:
		mult *= 1.12
	if _shop_level >= 4:
		mult *= 1.15
	return BASE_FLIP_BURN_WINDOW * mult


func _get_ready_burn_window() -> float:
	var mult: float = float(_staff_profile.get("forgive_mult", 1.0))
	if _shop_level >= 4:
		mult *= 1.20
	return BASE_READY_BURN_WINDOW * mult


func _init_slots() -> void:
	_slots.clear()
	var unlocked_count := _get_unlocked_slot_count()
	for i in range(4):
		_slots.append({
			"state": SlotState.EMPTY if i < unlocked_count else SlotState.LOCKED,
			"cook_timer": 0.0,
			"burn_timer": 0.0,
			"fish_kind": "fish_common",
			"seasoning": "plain",
		})


func _init_customers() -> void:
	_customers.clear()
	for _i in range(3):
		_customers.append({"active": false})
	_spawn_customer_in_slot(0, _is_vip)
	_spawn_customer_in_slot(1, false)


func _process(delta: float) -> void:
	if not _running or _is_finished or _is_suspended():
		return

	_time_left -= delta
	if _time_left <= 0.0:
		_time_left = 0.0
		_finish_shift()
		return

	_update_grill(delta)
	_update_customers(delta)
	_update_mischief(delta)
	_sync_stage()
	_refresh_hud()


func _update_grill(delta: float) -> void:
	var cook_time := _get_cook_time()
	var flip_win := _get_flip_burn_window()
	var ready_win := _get_ready_burn_window()

	for i in range(4):
		var s: Dictionary = _slots[i]
		match int(s["state"]):
			SlotState.COOK_A:
				s["cook_timer"] = float(s["cook_timer"]) + delta
				if float(s["cook_timer"]) >= cook_time:
					s["state"] = SlotState.FLIP_READY
					s["burn_timer"] = 0.0
					MiniGameHelper.play_sfx_safe("grill_sizzle", -4.5, 0.08, 0.25)
			SlotState.FLIP_READY:
				s["burn_timer"] = float(s["burn_timer"]) + delta
				if float(s["burn_timer"]) >= flip_win:
					s["state"] = SlotState.BURNT
					_combo = 0
					MiniGameHelper.play_sfx_safe("cat_grumpy", -3.0, 0.08, 0.25)
					_tip_label.text = "哎呀！#%d 烤网小鱼烤焦冒黑烟了，快点击清理！" % (i + 1)
			SlotState.COOK_B:
				s["cook_timer"] = float(s["cook_timer"]) + delta
				if float(s["cook_timer"]) >= cook_time:
					if str(s["fish_kind"]) == "salmon":
						s["state"] = SlotState.READY_SEASONED
						s["seasoning"] = "salmon_gold"
					else:
						s["state"] = SlotState.READY_PLAIN
						s["seasoning"] = "plain"
					s["burn_timer"] = 0.0
					MiniGameHelper.play_sfx_safe("stage_sparkle", -6.0, 0.08, 0.25)
			SlotState.READY_PLAIN, SlotState.READY_SEASONED:
				s["burn_timer"] = float(s["burn_timer"]) + delta
				if float(s["burn_timer"]) >= ready_win:
					s["state"] = SlotState.BURNT
					_combo = 0
					MiniGameHelper.play_sfx_safe("cat_grumpy", -3.0, 0.08, 0.25)
					_tip_label.text = "#%d 烤网放太久烤糊啦！点一下丢掉重新烤~" % (i + 1)


func _update_customers(delta: float) -> void:
	_spawn_cust_timer -= delta
	if _spawn_cust_timer <= 0.0:
		_spawn_cust_timer = randf_range(2.0, 3.5)
		for i in range(3):
			if not bool(_customers[i].get("active", false)):
				_spawn_customer_in_slot(i, false)
				break

	for i in range(3):
		var c: Dictionary = _customers[i]
		if not bool(c.get("active", false)):
			continue
		c["patience"] = float(c["patience"]) - delta
		if float(c["patience"]) <= 0.0:
			c["active"] = false
			_combo = 0
			_tip_label.text = "「%s」等急了喵呜一声走掉了，连击中断！" % str(c.get("name", "小猫"))


func _update_mischief(delta: float) -> void:
	if _mischief_active:
		_mischief_timer -= delta
		if _mischief_timer <= 0.0:
			_mischief_active = false
			_mischief_btn.visible = false
			_combo = 0
			_tip_label.text = "没拦住！捣蛋小猫得逞跑掉了…"
		else:
			var prefix := "奶牛猫在推盘子！点此接住" if _mischief_type == "tuxedo" else "大橘探头偷吃！点此拦住"
			_mischief_btn.text = "【捣蛋警报】%s (%.1fs)" % [prefix, _mischief_timer]
	else:
		_next_mischief_cd -= delta
		if _next_mischief_cd <= 0.0:
			_mischief_active = true
			_mischief_type = "tuxedo" if randf() < 0.5 else "orange"
			_mischief_timer = 3.8
			_next_mischief_cd = randf_range(9.5, 13.5)
			_mischief_btn.visible = true
			MiniGameHelper.play_sfx_safe("mischief_alert", -1.5, 0.04)
			AudioManager.vibrate(25)


func _on_mischief_tapped() -> void:
	if not _mischief_active or not _running:
		return
	_mischief_active = false
	_mischief_btn.visible = false
	var bonus := 20 if _mischief_type == "tuxedo" else 15
	_mischief_bonus_coins += bonus
	MiniGameHelper.play_sfx_safe("coin_earn", -1.0, 0.05)
	MiniGameHelper.play_sfx_safe("cat_happy", -3.0, 0.10)
	AudioManager.vibrate(20)
	if _mischief_type == "tuxedo":
		_tip_label.text = "神反应！稳稳接住奶牛猫推出来的盘子！围观打赏 +%d（需至少出餐 1 份才计入营业）" % bonus
	else:
		_tip_label.text = "咚！把偷吃大橘弹了回去！围观打赏 +%d（需至少出餐 1 份才计入营业）" % bonus


func _get_avail(item_id: String) -> int:
	return MiniGameHelper.get_virtual_count(_initial_stock, _session_items_used, _session_fish_used, item_id)


func _consume_virtual(item_id: String, qty: int = 1) -> bool:
	if _get_avail(item_id) < qty:
		return false
	if item_id == "fish_common":
		_session_fish_used += qty
	else:
		_session_items_used[item_id] = int(_session_items_used.get(item_id, 0)) + qty
	return true


func _on_quick_put_fish() -> void:
	if not _running:
		return
	for i in range(4):
		if int(_slots[i]["state"]) == SlotState.EMPTY:
			_start_cooking_slot(i, "fish_common")
			return
	_tip_label.text = "烤架全满啦！先翻面或出餐吧~"


func _on_quick_put_salmon() -> void:
	if not _running:
		return
	if not _unlocked_recipe_ids.has("grill_golden_salmon"):
		return
	for i in range(4):
		if int(_slots[i]["state"]) == SlotState.EMPTY:
			_start_cooking_slot(i, "salmon")
			return
	_tip_label.text = "烤架全满啦！先空出一个烤位再烤三文鱼~"


func _on_season_seaweed() -> void:
	if not _running:
		return
	for i in range(4):
		var s: Dictionary = _slots[i]
		if int(s["state"]) == SlotState.READY_PLAIN and str(s["fish_kind"]) == "fish_common":
			# P1-11：撒海苔绝不重置 burn_timer，防止无限续命
			s["state"] = SlotState.READY_SEASONED
			s["seasoning"] = "seaweed"
			if _stage.has_method("trigger_season_sparkle"):
				_stage.call("trigger_season_sparkle", i, Color("#4FA66B"))
			MiniGameHelper.play_sfx_safe("bowl_plop", -2.5, 0.08)
			AudioManager.vibrate(15)
			_tip_label.text = "#%d 烤网撒上香脆海苔！点击烤网出餐~" % (i + 1)
			_sync_stage()
			return
	_tip_label.text = "目前没有刚烤好的原味熟鱼可以撒海苔~"


func _on_season_honey_yuzu() -> void:
	if not _running or not _unlocked_recipe_ids.has("grill_honey_yuzu"):
		return
	if _get_avail("pumpkin") <= 0:
		_tip_label.text = "蒸南瓜不足！无法刷蜜柚酱，可点击顾客卡片免费换单~"
		MiniGameHelper.play_sfx_safe("cat_grumpy", -3.0, 0.05)
		return
	for i in range(4):
		var s: Dictionary = _slots[i]
		if int(s["state"]) == SlotState.READY_PLAIN and str(s["fish_kind"]) == "fish_common":
			if not _consume_virtual("pumpkin", 1):
				return
			# P1-11：不重置 burn_timer
			s["state"] = SlotState.READY_SEASONED
			s["seasoning"] = "honey_yuzu"
			if _stage.has_method("trigger_season_sparkle"):
				_stage.call("trigger_season_sparkle", i, Color("#F5C342"))
			MiniGameHelper.play_sfx_safe("bowl_plop", -2.0, 0.06)
			AudioManager.vibrate(16)
			_tip_label.text = "#%d 刷上清甜南瓜蜜柚酱（耗蒸南瓜×1）！点击出餐~" % (i + 1)
			_refresh_bottom_buttons()
			_sync_stage()
			return
	_tip_label.text = "目前没有刚烤好的原味熟鱼可以刷蜜柚酱~"


func _on_slot_pressed(idx: int) -> void:
	if not _running or idx < 0 or idx >= _slots.size():
		return
	var s: Dictionary = _slots[idx]
	match int(s["state"]):
		SlotState.LOCKED:
			var req_lv: int = 2 if idx == 2 else 3
			_tip_label.text = "回小镇把烤鱼摊升到 Lv.%d 即可解锁 #%d 烤位！" % [req_lv, idx + 1]
		SlotState.EMPTY:
			_start_cooking_slot(idx, "fish_common")
		SlotState.COOK_A:
			_tip_label.text = "A 面还没熟透，再烤一下下~"
		SlotState.FLIP_READY:
			s["state"] = SlotState.COOK_B
			s["cook_timer"] = 0.0
			s["burn_timer"] = 0.0
			if _stage.has_method("trigger_flip_anim"):
				_stage.call("trigger_flip_anim", idx)
			MiniGameHelper.play_sfx_safe("grill_flip", -1.5, 0.08)
			AudioManager.vibrate(18)
			_tip_label.text = "漂亮翻面！烤完 B 面就能调味或出餐！"
		SlotState.COOK_B:
			_tip_label.text = "B 面正在滋滋冒油，马上就好！"
		SlotState.READY_PLAIN, SlotState.READY_SEASONED:
			var dish_season: String = str(s["seasoning"])
			if not _serve_matching_customer(dish_season, idx):
				if dish_season == "plain":
					_tip_label.text = "当前顾客想吃调味烤鱼！请先点下方撒海苔/刷蜜柚酱，或点顾客换单~"
				else:
					_tip_label.text = "暂时没有点这道菜的顾客，稍等下一位或点顾客换单~"
				MiniGameHelper.play_sfx_safe("ui_click", -4.0, 0.04)
				return
			s["state"] = SlotState.EMPTY
			s["cook_timer"] = 0.0
			s["burn_timer"] = 0.0
			s["seasoning"] = "plain"
		SlotState.BURNT:
			s["state"] = SlotState.EMPTY
			s["cook_timer"] = 0.0
			s["burn_timer"] = 0.0
			s["seasoning"] = "plain"
			MiniGameHelper.play_sfx_safe("ui_click", -2.0, 0.08)
			_tip_label.text = "已丢弃焦黑鱼干，#%d 烤网空出来了！" % (idx + 1)
	_refresh_bottom_buttons()
	_sync_stage()


func _on_customer_clicked(cust_idx: int) -> void:
	if not _running or cust_idx < 0 or cust_idx >= _customers.size():
		return
	var c: Dictionary = _customers[cust_idx]
	if not bool(c.get("active", false)):
		return
	if not _is_order_craftable(str(c.get("recipe_id", "grill_classic_dried"))):
		# P2-02：缺料时允许玩家主动免费换一份现有库存可做的菜谱
		var alt_id: String = _pick_craftable_recipe_id()
		if alt_id.is_empty():
			_tip_label.text = "仓库鲜鱼和三文鱼都用完啦！点左上角回小镇去码头钓鱼补货吧~"
			return
		_apply_recipe_to_customer(c, alt_id)
		MiniGameHelper.play_sfx_safe("ui_click", -1.5, 0.06)
		_tip_label.text = "已为「%s」沟通改单为【%s】！" % [str(c.get("name", "小猫")), str(c.get("order_label", ""))]
		_sync_stage()


func _start_cooking_slot(idx: int, fish_kind: String) -> void:
	if not _consume_virtual(fish_kind, 1):
		var item_cn := "肥美三文鱼" if fish_kind == "salmon" else "鲜小鱼"
		_tip_label.text = "仓库「%s」库存不足！可改烤其他原料或回小镇补货~" % item_cn
		MiniGameHelper.play_sfx_safe("cat_grumpy", -3.0, 0.06)
		return
	_slots[idx]["state"] = SlotState.COOK_A
	_slots[idx]["cook_timer"] = 0.0
	_slots[idx]["burn_timer"] = 0.0
	_slots[idx]["fish_kind"] = fish_kind
	_slots[idx]["seasoning"] = "plain"
	MiniGameHelper.play_sfx_safe("grill_sizzle", -2.5, 0.08, 0.15)
	AudioManager.vibrate(12)
	_refresh_bottom_buttons()
	_sync_stage()


func _serve_matching_customer(dish_seasoning: String, slot_idx: int) -> bool:
	var best_idx := -1
	var min_patience := 999.0
	for i in range(3):
		var c: Dictionary = _customers[i]
		if bool(c.get("active", false)) and str(c.get("want_seasoning", "plain")) == dish_seasoning:
			if float(c["patience"]) < min_patience:
				min_patience = float(c["patience"])
				best_idx = i
	if best_idx == -1:
		return false

	var served_c: Dictionary = _customers[best_idx]
	var base_price: int = int(served_c.get("base_coins", 36))
	var is_feat: bool = bool(served_c.get("is_featured", false))
	var is_vip_c: bool = bool(served_c.get("is_vip", false))

	served_c["active"] = false
	_served_count += 1
	_combo += 1

	# P2-05：Lv.3 高连击倍率，Lv.4 秘制炙烤 +20% 售价
	var combo_step: int = 6 if _shop_level >= 3 else 4
	var combo_cap: int = 36 if _shop_level >= 3 else 24
	var lv_mult: float = 1.20 if _shop_level >= 4 else 1.0
	var feat_mult: float = 1.10 if is_feat else 1.0
	var vip_mult: float = 1.35 if is_vip_c else 1.0
	var reward: int = int(round(float(base_price + mini(_combo * combo_step, combo_cap)) * lv_mult * feat_mult * vip_mult))
	_total_coins += reward

	if _stage.has_method("trigger_serve_effect"):
		_stage.call("trigger_serve_effect", best_idx, slot_idx, "+%d (x%d)" % [reward, _combo])
	MiniGameHelper.play_sfx_safe("coin_earn", -1.5, 0.06)
	MiniGameHelper.play_sfx_safe("cat_happy", -3.0, 0.08)
	AudioManager.vibrate(22)
	_tip_label.text = "出餐成功！连击 x%d，本单 +%d 小鱼干！" % [_combo, reward]
	return true


func _is_order_craftable(recipe_id: String) -> bool:
	var spec: Dictionary = RECIPE_SPECS.get(recipe_id, RECIPE_SPECS["grill_classic_dried"])
	var fk: String = str(spec["fish_kind"])
	if _get_avail(fk) <= 0:
		return false
	var extra: String = str(spec["extra_item"])
	if not extra.is_empty() and _get_avail(extra) <= 0:
		return false
	return true


func _pick_craftable_recipe_id() -> String:
	for rid in _unlocked_recipe_ids:
		if _is_order_craftable(rid):
			return rid
	return ""


func _pick_order_recipe_id(prefer_signature: bool) -> String:
	var pool: Array[String] = []
	for rid in _unlocked_recipe_ids:
		if _is_order_craftable(rid):
			pool.append(rid)
			if rid == _featured_recipe_id:
				pool.append(rid)
	if pool.is_empty():
		# 即使缺料也给出一个明确菜谱并在界面提示缺料与换单
		return _unlocked_recipe_ids[randi() % _unlocked_recipe_ids.size()]
	if prefer_signature and pool.size() > 1:
		return pool[pool.size() - 1]
	return pool[randi() % pool.size()]


func _apply_recipe_to_customer(c: Dictionary, recipe_id: String) -> void:
	var spec: Dictionary = RECIPE_SPECS.get(recipe_id, RECIPE_SPECS["grill_classic_dried"])
	c["recipe_id"] = recipe_id
	c["want_seasoning"] = str(spec["seasoning"])
	c["order_label"] = str(spec["label"])
	c["base_coins"] = int(spec["base_coins"])
	c["is_featured"] = (recipe_id == _featured_recipe_id)


func _spawn_customer_in_slot(idx: int, force_vip: bool) -> void:
	var pool: Array[Dictionary] = [
		{"id": "cat_orange", "name": "大橘"},
		{"id": "cat_ragdoll", "name": "布偶"},
		{"id": "cat_calico", "name": "三花"},
		{"id": "cat_tuxedo", "name": "奶牛猫"},
		{"id": "cat_bsh", "name": "英短"},
		{"id": "cat_ash", "name": "美短"},
	]
	var spawn_vip: bool = force_vip and not _vip_spawned
	var sp_id: String = ""
	var cname: String = ""
	if spawn_vip:
		_vip_spawned = true
		sp_id = str(_vip_persona.get("species_id", "cat_ragdoll"))
		cname = str(_vip_persona.get("name", "VIP评审"))
	else:
		var pick: Dictionary = pool[randi() % pool.size()]
		sp_id = str(pick["id"])
		cname = str(pick["name"])

	var pat_mult: float = float(_staff_profile.get("patience_mult", 1.0))
	var max_p: float = (22.0 if spawn_vip else 17.5) * pat_mult
	var rid: String = _pick_order_recipe_id(spawn_vip)
	var cust := {
		"active": true,
		"is_vip": spawn_vip,
		"species_id": sp_id,
		"name": cname,
		"patience": max_p,
		"max_patience": max_p,
	}
	_apply_recipe_to_customer(cust, rid)
	_customers[idx] = cust


func _refresh_bottom_buttons() -> void:
	var fish_av: int = _get_avail("fish_common")
	_put_fish_btn.text = "放鲜鱼(余%d)" % fish_av
	_put_fish_btn.disabled = fish_av <= 0

	var has_sw: bool = _unlocked_recipe_ids.has("grill_seaweed_secret")
	_season_btn.visible = has_sw
	_season_btn.text = "撒海苔"

	var has_hy: bool = _unlocked_recipe_ids.has("grill_honey_yuzu")
	_honey_btn.visible = has_hy
	var pump_av: int = _get_avail("pumpkin")
	_honey_btn.text = "蜜柚酱(瓜%d)" % pump_av
	_honey_btn.disabled = pump_av <= 0

	var has_sal: bool = _unlocked_recipe_ids.has("grill_golden_salmon")
	_salmon_btn.visible = has_sal
	var sal_av: int = _get_avail("salmon")
	_salmon_btn.text = "三文鱼(余%d)" % sal_av
	_salmon_btn.disabled = sal_av <= 0


func _sync_stage() -> void:
	var cook_time := _get_cook_time()
	var flip_win := _get_flip_burn_window()
	var ready_win := _get_ready_burn_window()

	var stage_slots: Array[Dictionary] = []
	for s in _slots:
		var st: int = int(s["state"])
		var safe_r: float = 1.0
		if st == SlotState.FLIP_READY:
			safe_r = clampf(1.0 - float(s["burn_timer"]) / maxf(0.1, flip_win), 0.0, 1.0)
		elif st == SlotState.READY_PLAIN or st == SlotState.READY_SEASONED:
			safe_r = clampf(1.0 - float(s["burn_timer"]) / maxf(0.1, ready_win), 0.0, 1.0)
		stage_slots.append({
			"state": st,
			"fish_kind": str(s["fish_kind"]),
			"seasoning": str(s["seasoning"]),
			"cook_ratio": clampf(float(s["cook_timer"]) / maxf(0.1, cook_time), 0.0, 1.0),
			"safe_ratio": safe_r,
		})

	var stage_custs: Array[Dictionary] = []
	for c in _customers:
		var copy := c.duplicate()
		if bool(copy.get("active", false)):
			copy["out_of_stock"] = not _is_order_craftable(str(copy.get("recipe_id", "grill_classic_dried")))
		stage_custs.append(copy)

	_stage.set("slots_data", stage_slots)
	_stage.set("customers_data", stage_custs)
	_stage.set("combo_count", _combo)


func _refresh_hud() -> void:
	var live_coins: int = _total_coins + (_mischief_bonus_coins if _served_count > 0 else 0)
	_status_label.text = "炙烤小鱼干摊 Lv.%d (%d格炉) | ⏱ %02ds\n已出餐: %d | 连击: x%d | 本局: +%d" % [
		_shop_level, _get_unlocked_slot_count(), ceili(_time_left), _served_count, _combo, live_coins
	]

	var parts: Array[String] = []
	if _is_vip:
		parts.append("★ VIP 探店目标：完整收摊且 ≥2★（出餐 ≥3 份）")
	if _is_festival:
		parts.append("海滨鱼干节 · 额外小费")
	if bool(_staff_profile.get("has_staff", false)):
		parts.append(str(_staff_profile.get("summary_tag", "")))
	if parts.is_empty():
		_info_banner.visible = false
	else:
		_info_banner.visible = true
		_info_banner.text = "  |  ".join(parts)


func _finish_shift() -> void:
	if _is_finished:
		return
	_is_finished = true
	_running = false

	var res := MiniGameHelper.build_result(_context, _building_id)
	# P1-04：严禁零出餐空转完成与扣鱼！
	if _served_count > 0:
		var raw_coins: int = _total_coins + _mischief_bonus_coins
		var tips: Dictionary = MiniGameHelper.compute_bonus_tips(raw_coins, _staff_profile, _is_festival)
		var stars: int = 3 if _served_count >= 6 else (2 if _served_count >= 3 else 1)

		res.completed = true
		res.full_clear = true
		res.stars = stars
		res.staff_tip = int(tips["staff_tip"])
		res.festival_tip = int(tips["festival_tip"])
		res.coins_earned = raw_coins + res.staff_tip + res.festival_tip
		res.fish_used = _session_fish_used
		res.items_used = _session_items_used.duplicate(true)
		res.fever_duration_sec = 60.0 if stars >= 2 else 30.0
		MiniGameHelper.play_sfx_safe("stage_sparkle", -1.0, 0.02)
	else:
		res.completed = false
		res.full_clear = false
		res.stars = 0
		res.coins_earned = 0
		res.fish_used = 0
		res.items_used = {}
		res.fever_duration_sec = 0.0

	MiniGameBridge.finish_minigame(res)
	queue_free()


func _on_back_pressed() -> void:
	if _is_finished:
		return
	_is_finished = true
	_running = false
	MiniGameHelper.play_sfx_safe("ui_click")

	var res := MiniGameHelper.build_result(_context, _building_id)
	# P1-04：中退仅结已实际出餐部分与对应已消耗原料，绝不触发整局 full_clear 或热潮
	if _served_count > 0:
		var raw_coins: int = _total_coins + _mischief_bonus_coins
		var tips: Dictionary = MiniGameHelper.compute_bonus_tips(raw_coins, _staff_profile, _is_festival)
		res.completed = true
		res.full_clear = false
		res.stars = 2 if _served_count >= 3 else 1
		res.staff_tip = int(tips["staff_tip"])
		res.festival_tip = int(tips["festival_tip"])
		res.coins_earned = raw_coins + res.staff_tip + res.festival_tip
		res.fish_used = _session_fish_used
		res.items_used = _session_items_used.duplicate(true)
		res.fever_duration_sec = 0.0
	else:
		res.completed = false
		res.full_clear = false
		res.stars = 0
		res.coins_earned = 0
		res.fish_used = 0
		res.items_used = {}
		res.fever_duration_sec = 0.0

	MiniGameBridge.finish_minigame(res)
	queue_free()
