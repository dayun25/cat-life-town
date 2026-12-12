extends Control

## 鲜食猫饭馆完整玩法控制器
## 整改要点：
## - P1-04：中退仅结已出餐订单与对应消耗原料；零出餐不计完成；整局 3 单完成设 full_clear=true
## - P1-11：用 _process 状态机替代裸 await 定时器，彻底杜绝等待动画期间返回导致的二次结算或释放后访问
## - P2-02：根据 RecipeManager & RecipeCatalog 驱动订单池（三文鱼蛋黄/鸡胸南瓜/鸭肉冻干/猫薄荷舒芙蕾/海皇满汉碗）；
##          真实按碗内仓库食材记录 items_used，绝不扣普通鲜鱼，缺料支持主动换菜/补货，杜绝负库存
## - P2-03：店员提供切肉提速（高好感/天赋 1 刀入碗）+ 小费 + 熟客偏好提醒
## - P2-05：取消直白剧透提示与“全加无惩罚”，引入乱加多余食材降星扣分与熟客记忆
## - P2-06：VIP 评审真实登台点招牌菜；节庆氛围与额外小费；不发重复结算 Toast
## - P3-07/P3-08：1/2/3、Q/W/E、A/S/D、空格切肉、回车上菜、Esc 退出 + 高对比度按钮

enum ServeAnim { IDLE, SNIFF, REACT }

const WAREHOUSE_INGREDIENTS: Array[String] = [
	"salmon", "chicken", "duck", "pumpkin", "egg_yolk", "catnip"
]

const RECIPE_ORDER_TEMPLATES: Dictionary = {
	"meal_salmon_yolk": {
		"recipe_id": "meal_salmon_yolk",
		"title": "经典三文鱼蛋黄碗",
		"species": "cat_ragdoll",
		"quote": "本喵最近掉毛好烦，想吃海鲜搭绵密蛋黄！千万别放硬硬的橙色根茎菜！",
		"memory_hint": "偏爱美毛鲜食 · 忌口脆胡萝卜",
		"required": ["salmon", "egg_yolk"],
		"disliked": ["carrot"],
		"likes_catnip": false,
		"base_coins": 75,
	},
	"meal_chicken_pumpkin": {
		"recipe_id": "meal_chicken_pumpkin",
		"title": "发腮鸡胸南瓜泥",
		"species": "cat_orange",
		"quote": "我要发腮长肉肉！嫩鸡胸拌蒸南瓜泥，再给我挤上一大圈香浓肉泥猫条~",
		"memory_hint": "食量担当 · 对猫薄荷毫无抵抗力",
		"required": ["chicken", "pumpkin", "cat_strip"],
		"disliked": [],
		"likes_catnip": true,
		"base_coins": 80,
	},
	"meal_duck_platter": {
		"recipe_id": "meal_duck_platter",
		"title": "清火鸭肉冻干拼盘",
		"species": "cat_calico",
		"quote": "天气有点燥，听说新研发了鸭肉配酥脆冻干？顺便别放胡萝卜哦~",
		"memory_hint": "偏爱降火清淡 · 惊喜彩蛋：猫薄荷",
		"required": ["duck", "freeze_dried"],
		"disliked": ["carrot"],
		"likes_catnip": true,
		"base_coins": 105,
	},
	"meal_catnip_souffle": {
		"recipe_id": "meal_catnip_souffle",
		"title": "猫薄荷梦幻舒芙蕾",
		"species": "cat_bsh",
		"quote": "慕名而来！来一份蛋黄打底、挤上香浓猫条再撒新鲜猫薄荷的梦幻舒芙蕾！",
		"memory_hint": "招牌甜品客 · 忌口胡萝卜",
		"required": ["egg_yolk", "cat_strip", "catnip"],
		"disliked": ["carrot"],
		"likes_catnip": true,
		"base_coins": 145,
	},
	"meal_tuna_feast": {
		"recipe_id": "meal_tuna_feast",
		"title": "海皇金枪鱼满汉碗",
		"species": "cat_ash",
		"quote": "今天要犒劳自己！厚切海鲜三文鱼、熟蛋黄、脆冻干一个都不能少！",
		"memory_hint": "高端食客 · 忌口胡萝卜 · 喜欢猫薄荷点缀",
		"required": ["salmon", "egg_yolk", "freeze_dried"],
		"disliked": ["carrot"],
		"likes_catnip": true,
		"base_coins": 210,
	},
}

const ITEM_CN: Dictionary = {
	"salmon": "三文鱼",
	"chicken": "鸡胸肉",
	"duck": "鸭肉",
	"pumpkin": "蒸南瓜",
	"egg_yolk": "熟蛋黄",
	"carrot": "胡萝卜",
	"cat_strip": "肉泥猫条",
	"freeze_dried": "冻干碎",
	"catnip": "猫薄荷",
}

var _context: MiniGameContext
var _building_id: String = "shop_cat_meal"
var _shop_level: int = 1
var _staff_profile: Dictionary = {}
var _is_vip: bool = false
var _is_festival: bool = false
var _vip_persona: Dictionary = {}

var _unlocked_recipe_ids: Array[String] = []
var _featured_recipe_id: String = ""
var _initial_stock: Dictionary = {}
var _session_items_used: Dictionary = {}

var _shift_orders: Array[Dictionary] = []
var _order_idx: int = 0
var _orders_served: int = 0
var _bowl_items: Array[String] = []
var _total_coins: int = 0
var _total_stars: int = 0

var _is_busy: bool = false
var _is_finishing: bool = false
var _exiting: bool = false
var _is_squeezing: bool = false
var _squeeze_t: float = 0.0
var _app_paused: bool = false
var _window_unfocused: bool = false

# _process 驱动的上菜嗅闻/反应状态机（彻底取代 await 定时器）
var _serve_anim: ServeAnim = ServeAnim.IDLE
var _serve_anim_timer: float = 0.0
var _pending_eval: Dictionary = {}

@onready var _stage: Control = $RootVBox/MainRow/StagePanel/CatMealStage
@onready var _status_label: Label = $RootVBox/TopBar/StatusLabel
@onready var _info_banner: Label = $RootVBox/InfoBanner
@onready var _dish_title_label: Label = $RootVBox/MainRow/StagePanel/OrderBubble/VBox/DishTitleLabel
@onready var _quote_label: Label = $RootVBox/MainRow/StagePanel/OrderBubble/VBox/QuoteLabel
@onready var _hint_label: Label = $RootVBox/MainRow/StagePanel/OrderBubble/VBox/HintLabel
@onready var _board_tip: Label = $RootVBox/MainRow/StagePanel/BoardTipLabel
@onready var _salmon_btn: Button = $RootVBox/MainRow/ShelfPanel/ShelfVBox/MeatRow/SalmonBtn
@onready var _chicken_btn: Button = $RootVBox/MainRow/ShelfPanel/ShelfVBox/MeatRow/ChickenBtn
@onready var _duck_btn: Button = $RootVBox/MainRow/ShelfPanel/ShelfVBox/MeatRow/DuckBtn
@onready var _pumpkin_btn: Button = $RootVBox/MainRow/ShelfPanel/ShelfVBox/SideRow/PumpkinBtn
@onready var _yolk_btn: Button = $RootVBox/MainRow/ShelfPanel/ShelfVBox/SideRow/YolkBtn
@onready var _carrot_btn: Button = $RootVBox/MainRow/ShelfPanel/ShelfVBox/SideRow/CarrotBtn
@onready var _squeeze_btn: Button = $RootVBox/MainRow/ShelfPanel/ShelfVBox/TopRow/SqueezeBtn
@onready var _freeze_btn: Button = $RootVBox/MainRow/ShelfPanel/ShelfVBox/TopRow/FreezeBtn
@onready var _catnip_btn: Button = $RootVBox/MainRow/ShelfPanel/ShelfVBox/TopRow/CatnipBtn
@onready var _serve_btn: Button = $RootVBox/MainRow/ShelfPanel/ShelfVBox/ActionRow/ServeBtn
@onready var _clear_btn: Button = $RootVBox/MainRow/ShelfPanel/ShelfVBox/ActionRow/ClearBtn
@onready var _swap_btn: Button = $RootVBox/MainRow/ShelfPanel/ShelfVBox/ActionRow/SwapOrderBtn
@onready var _back_btn: Button = $RootVBox/TopBar/BackBtn


func _ready() -> void:
	SafeAreaHelper.apply_to_control($RootVBox, 20.0, 20.0, -20.0, -20.0)
	_stage.meat_chopped.connect(_on_meat_chopped)
	_back_btn.pressed.connect(_on_back_pressed)
	_clear_btn.pressed.connect(_on_clear_pressed)
	_swap_btn.pressed.connect(_on_swap_order_pressed)
	_serve_btn.pressed.connect(_on_serve_pressed)

	_salmon_btn.pressed.connect(func(): _select_meat("salmon"))
	_chicken_btn.pressed.connect(func(): _select_meat("chicken"))
	_duck_btn.pressed.connect(func(): _select_meat("duck"))

	_pumpkin_btn.pressed.connect(func(): _add_bowl_item("pumpkin"))
	_yolk_btn.pressed.connect(func(): _add_bowl_item("egg_yolk"))
	_carrot_btn.pressed.connect(func(): _add_bowl_item("carrot"))

	_freeze_btn.pressed.connect(func(): _add_bowl_item("freeze_dried"))
	_catnip_btn.pressed.connect(func(): _add_bowl_item("catnip"))

	_squeeze_btn.button_down.connect(_start_squeeze)
	_squeeze_btn.button_up.connect(_stop_squeeze)

	_apply_food_button_icons()
	MiniGameHelper.style_accessible_button(_back_btn, "wood", 16)
	MiniGameHelper.style_accessible_button(_clear_btn, "cream", 16)
	MiniGameHelper.style_accessible_button(_swap_btn, "gold", 16)
	MiniGameHelper.style_accessible_button(_serve_btn, "coral", 18)
	_serve_btn.icon = StorybookUI.load_icon("res://assets/textures/ui/icon_bell_serve.png", 38)
	MiniGameHelper.style_accessible_button(_squeeze_btn, "gold", 16)
	MiniGameHelper.style_accessible_button(_catnip_btn, "mint", 16)
	MiniGameHelper.style_accessible_button(_freeze_btn, "cream", 16)
	for b in [_salmon_btn, _chicken_btn, _duck_btn, _pumpkin_btn, _yolk_btn, _carrot_btn]:
		MiniGameHelper.style_accessible_button(b, "cream", 16)

	if _context == null:
		start_with_context(null)


func start_with_context(ctx: MiniGameContext) -> void:
	_context = ctx
	_is_finishing = false
	_exiting = false
	_stop_squeeze()
	_serve_anim = ServeAnim.IDLE
	_serve_anim_timer = 0.0
	_pending_eval.clear()

	_building_id = MiniGameHelper.resolve_building_id(ctx, "shop_cat_meal")
	_shop_level = MiniGameHelper.resolve_building_level(ctx, _building_id)
	_staff_profile = MiniGameHelper.resolve_staff_profile(ctx, _building_id)
	_is_vip = MiniGameHelper.is_vip_shift(ctx, _building_id)
	_is_festival = MiniGameHelper.is_festival_shift(ctx)
	_vip_persona = MiniGameHelper.get_vip_persona()

	_initial_stock = MiniGameHelper.read_initial_stock(ctx)
	_session_items_used.clear()
	_total_coins = 0
	_total_stars = 0
	_order_idx = 0
	_orders_served = 0

	# 高羁绊或擅长店员：砧板只需划 1 刀即切丁入碗（玩家一眼可感知的店员加成，P2-03）
	var fast_chop: bool = bool(_staff_profile.get("has_staff", false)) and (
		bool(_staff_profile.get("is_talent_match", false)) or int(_staff_profile.get("bond_level", 1)) >= 3
	)
	_stage.set("chops_required", 1 if fast_chop else 2)
	_stage.set("is_festival", _is_festival)

	_build_recipe_driven_orders()
	_load_current_order()


func _build_recipe_driven_orders() -> void:
	_unlocked_recipe_ids.clear()
	var list: Array[Dictionary] = MiniGameHelper.get_unlocked_shop_recipes("shop_cat_meal")
	for entry in list:
		var rid: String = str(entry.get("id", ""))
		if RECIPE_ORDER_TEMPLATES.has(rid) and not _unlocked_recipe_ids.has(rid):
			_unlocked_recipe_ids.append(rid)
	if _unlocked_recipe_ids.is_empty():
		_unlocked_recipe_ids = ["meal_salmon_yolk", "meal_chicken_pumpkin"]
	_featured_recipe_id = MiniGameHelper.get_featured_recipe_id("shop_cat_meal")

	var chosen_rids: Array[String] = []
	# 1. 若有今日主打菜，优先排进本局订单
	if not _featured_recipe_id.is_empty() and _unlocked_recipe_ids.has(_featured_recipe_id):
		chosen_rids.append(_featured_recipe_id)
	# 2. 加入其余已解锁的招牌研发菜（让玩家研发新菜后立刻能接到对应订单！）
	var candidates: Array[String] = _unlocked_recipe_ids.duplicate()
	candidates.shuffle()
	# 优先让非初始菜（新研发的菜）靠前出现
	candidates.sort_custom(func(a: String, b: String) -> bool:
		var a_starter: bool = (a == "meal_salmon_yolk" or a == "meal_chicken_pumpkin")
		var b_starter: bool = (b == "meal_salmon_yolk" or b == "meal_chicken_pumpkin")
		if a_starter != b_starter:
			return not a_starter
		return false
	)
	for rid in candidates:
		if chosen_rids.size() >= 3:
			break
		if not chosen_rids.has(rid):
			chosen_rids.append(rid)
	while chosen_rids.size() < 3:
		chosen_rids.append(_unlocked_recipe_ids[chosen_rids.size() % _unlocked_recipe_ids.size()])

	_shift_orders.clear()
	for i in range(3):
		var rid: String = chosen_rids[i]
		var order: Dictionary = (RECIPE_ORDER_TEMPLATES[rid] as Dictionary).duplicate(true)
		order["is_featured"] = (rid == _featured_recipe_id)
		order["is_vip"] = false
		if _is_vip and i == 2:
			order["is_vip"] = true
			order["species"] = str(_vip_persona.get("species_id", order["species"]))
			order["vip_name"] = str(_vip_persona.get("name", "VIP评审"))
			order["quote"] = "本评审专程来品鉴「%s」，请精准配比、别乱放多余配料哦！" % str(order["title"])
		_shift_orders.append(order)


func _is_suspended() -> bool:
	return _app_paused or _window_unfocused


func _clear_transient_inputs() -> void:
	_stop_squeeze()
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
	if _is_finishing or _exiting or _is_suspended():
		return
	if event.is_action_pressed("ui_cancel"):
		accept_event()
		_on_back_pressed()
		return
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if ke.keycode == KEY_A:
		if ke.pressed and not ke.echo:
			accept_event()
			_start_squeeze()
		elif not ke.pressed:
			_stop_squeeze()
		return
	if not ke.pressed or ke.echo or _is_busy:
		return
	match ke.keycode:
		KEY_1:
			accept_event()
			_select_meat("salmon")
		KEY_2:
			accept_event()
			_select_meat("chicken")
		KEY_3:
			accept_event()
			_select_meat("duck")
		KEY_SPACE:
			if _stage.has_method("chop_once_from_keyboard") and str(_stage.get("board_meat")) != "":
				accept_event()
				_stage.call("chop_once_from_keyboard")
		KEY_Q:
			accept_event()
			_add_bowl_item("pumpkin")
		KEY_W:
			accept_event()
			_add_bowl_item("egg_yolk")
		KEY_E:
			accept_event()
			_add_bowl_item("carrot")
		KEY_S:
			accept_event()
			_add_bowl_item("freeze_dried")
		KEY_D:
			accept_event()
			_add_bowl_item("catnip")
		KEY_R:
			if _swap_btn.visible:
				accept_event()
				_on_swap_order_pressed()
		KEY_BACKSPACE:
			accept_event()
			_on_clear_pressed()
		KEY_ENTER, KEY_KP_ENTER:
			accept_event()
			_on_serve_pressed()


func _process(delta: float) -> void:
	if _is_finishing or _exiting or _is_suspended():
		return

	if _serve_anim == ServeAnim.SNIFF:
		_serve_anim_timer -= delta
		if _serve_anim_timer <= 0.0:
			_apply_serve_outcome()
		return
	elif _serve_anim == ServeAnim.REACT:
		_serve_anim_timer -= delta
		if _serve_anim_timer <= 0.0:
			_serve_anim = ServeAnim.IDLE
			_order_idx += 1
			if _order_idx < _shift_orders.size():
				_load_current_order()
			else:
				_finish_shift()
		return

	if _is_squeezing and not _is_busy:
		_squeeze_t += delta / 0.50
		_stage.squeeze_progress = clampf(_squeeze_t, 0.0, 1.0)
		if _squeeze_t >= 1.0:
			_is_squeezing = false
			_squeeze_t = 0.0
			_stage.squeeze_progress = 0.0
			_add_bowl_item("cat_strip")
			AudioManager.vibrate(25)


func _start_squeeze() -> void:
	if not _is_busy and not _bowl_items.has("cat_strip"):
		_is_squeezing = true
		_squeeze_t = 0.0


func _stop_squeeze() -> void:
	_is_squeezing = false
	_squeeze_t = 0.0
	if _stage != null:
		_stage.squeeze_progress = 0.0


func _get_avail(item_id: String) -> int:
	if not WAREHOUSE_INGREDIENTS.has(item_id):
		return 999
	return MiniGameHelper.get_virtual_count(_initial_stock, _session_items_used, 0, item_id)


func _get_missing_items_for_order(order: Dictionary) -> Array[String]:
	var missing: Array[String] = []
	for raw_r in (order["required"] as Array):
		var rid := str(raw_r)
		if WAREHOUSE_INGREDIENTS.has(rid) and _get_avail(rid) <= 0:
			missing.append(rid)
	return missing


func _load_current_order() -> void:
	_is_busy = false
	_stop_squeeze()
	_serve_anim = ServeAnim.IDLE
	_bowl_items.clear()
	_stage.clear_stage()

	var order: Dictionary = _shift_orders[_order_idx]
	var sp_id: String = str(order["species"])
	var sp: SpeciesData = ResidentManager.species_catalog.get(sp_id) as SpeciesData if ResidentManager != null else null
	var is_vip_order: bool = bool(order.get("is_vip", false))
	_stage.set_customer(sp, is_vip_order)

	var title_prefix: String = "★VIP品鉴：" if is_vip_order else ("招牌主打·" if bool(order.get("is_featured", false)) else "点单：")
	_dish_title_label.text = "%s【%s】" % [title_prefix, str(order.get("title", "招牌猫饭"))]
	_quote_label.text = "「%s」" % str(order["quote"])

	# P2-05：不直接剧透按钮清单，而是给出熟客记忆与风味线索
	var resident_note: String = str(order.get("memory_hint", "细品猫咪点单再精准配料"))
	if ResidentManager != null and not is_vip_order:
		var known_inst: ResidentInstance = ResidentManager.get_instance_for_species(sp_id)
		if known_inst != null:
			resident_note = "熟客「%s」记忆：%s" % [known_inst.nickname, resident_note]
	_hint_label.text = resident_note

	var missing: Array[String] = _get_missing_items_for_order(order)
	if not missing.is_empty():
		var miss_names: Array[String] = []
		for m in missing:
			miss_names.append(str(ITEM_CN.get(m, m)))
		_swap_btn.visible = true
		_board_tip.text = "⚠ 仓库缺「%s」！可点「缺料换菜」改做现成菜，或回小镇补货~" % "、".join(miss_names)
	else:
		_swap_btn.visible = false
		var chop_req: int = int(_stage.get("chops_required"))
		_board_tip.text = "点主肉放上砧板，滑动切 %d 刀入碗；按需配料别乱加哦！" % chop_req

	_refresh_shelf_buttons()
	_refresh_top_status()


func _on_swap_order_pressed() -> void:
	if _is_busy or _is_finishing:
		return
	var cur_rid: String = str(_shift_orders[_order_idx].get("recipe_id", ""))
	var picked_rid: String = ""
	for rid in _unlocked_recipe_ids:
		if rid == cur_rid:
			continue
		var tpl: Dictionary = RECIPE_ORDER_TEMPLATES[rid]
		if _get_missing_items_for_order(tpl).is_empty():
			picked_rid = rid
			break
	if picked_rid.is_empty():
		# 兜底检测所有已解锁菜谱（含未缺料的其他菜）
		for rid in _unlocked_recipe_ids:
			var tpl: Dictionary = RECIPE_ORDER_TEMPLATES[rid]
			if _get_missing_items_for_order(tpl).is_empty():
				picked_rid = rid
				break
	if picked_rid.is_empty():
		_board_tip.text = "目前所有菜谱都缺主材啦！请点「← 回小镇」去产区采收补货~"
		MiniGameHelper.play_sfx_safe("cat_grumpy", -3.0, 0.05)
		return

	var old_order: Dictionary = _shift_orders[_order_idx]
	var new_order: Dictionary = (RECIPE_ORDER_TEMPLATES[picked_rid] as Dictionary).duplicate(true)
	new_order["is_featured"] = (picked_rid == _featured_recipe_id)
	new_order["is_vip"] = bool(old_order.get("is_vip", false))
	if new_order["is_vip"]:
		new_order["species"] = str(old_order.get("species", new_order["species"]))
		new_order["vip_name"] = str(old_order.get("vip_name", "VIP评审"))
		new_order["quote"] = "好的，那改尝你们家的「%s」吧！" % str(new_order["title"])
	_shift_orders[_order_idx] = new_order
	MiniGameHelper.play_sfx_safe("ui_click", -1.5, 0.06)
	_load_current_order()


func _select_meat(meat_id: String) -> void:
	if _is_busy:
		return
	var cn: String = str(ITEM_CN.get(meat_id, meat_id))
	if _get_avail(meat_id) <= 0:
		_board_tip.text = "仓库「%s」已缺货！可点「缺料换菜」或回小镇补货~" % cn
		MiniGameHelper.play_sfx_safe("cat_grumpy", -3.0, 0.05)
		return
	if _bowl_items.has(meat_id):
		_board_tip.text = "碗里已经有「%s」啦！" % cn
		return
	MiniGameHelper.play_sfx_safe("ui_click")
	_stage.put_meat_on_board(meat_id)
	var chop_req: int = int(_stage.get("chops_required"))
	_board_tip.text = "在左侧木砧板上滑动手指切「%s」（需 %d 刀）！" % [cn, chop_req]


func _on_meat_chopped(meat_id: String) -> void:
	_add_bowl_item(meat_id)
	_board_tip.text = "切好啦！已自动落入猫碗，继续加辅料或摇铃上菜~"


func _add_bowl_item(item_id: String) -> void:
	if _is_busy:
		return
	var cn: String = str(ITEM_CN.get(item_id, item_id))
	if _get_avail(item_id) <= 0:
		_board_tip.text = "仓库「%s」已用完，无法加入！" % cn
		MiniGameHelper.play_sfx_safe("cat_grumpy", -3.0, 0.05)
		return
	if not _bowl_items.has(item_id):
		_bowl_items.append(item_id)
		_stage.set_bowl_items(_bowl_items)
		MiniGameHelper.play_sfx_safe("bowl_plop", -2.0, 0.08)
		AudioManager.vibrate(12)
		_board_tip.text = "已加入「%s」！" % cn
		_refresh_shelf_buttons()


func _on_clear_pressed() -> void:
	if _is_busy:
		return
	_stop_squeeze()
	MiniGameHelper.play_sfx_safe("ui_click")
	_bowl_items.clear()
	_stage.clear_stage()
	_board_tip.text = "已清空猫碗（未上菜不扣库存），可以重新拼配~"
	_refresh_shelf_buttons()


func _on_serve_pressed() -> void:
	if _is_busy or _is_finishing or _exiting:
		return
	if _bowl_items.is_empty():
		_board_tip.text = "碗还是空的，先放点食材吧！"
		return

	# 二次核验库存非负（防并发/异常状态）
	for item_id in _bowl_items:
		if WAREHOUSE_INGREDIENTS.has(item_id) and _get_avail(item_id) <= 0:
			_board_tip.text = "「%s」库存不足，请清空重新拼配！" % str(ITEM_CN.get(item_id, item_id))
			return

	_is_busy = true
	_stop_squeeze()
	var order: Dictionary = _shift_orders[_order_idx]

	var pending_used: Dictionary = {}
	for item_id in _bowl_items:
		if WAREHOUSE_INGREDIENTS.has(item_id):
			pending_used[item_id] = int(pending_used.get(item_id, 0)) + 1

	var req: Array = order["required"]
	var disliked: Array = order["disliked"]
	var likes_catnip: bool = bool(order.get("likes_catnip", false))

	var has_disliked := false
	for bad in disliked:
		if _bowl_items.has(bad):
			has_disliked = true
			break

	var matched: int = 0
	for r in req:
		if _bowl_items.has(r):
			matched += 1

	# P2-05：计算多余乱加食材数量（排除必选与惊喜猫薄荷）
	var extra_count: int = 0
	for item in _bowl_items:
		if req.has(item):
			continue
		if item == "catnip" and likes_catnip:
			continue
		extra_count += 1

	var has_bonus_catnip: bool = _bowl_items.has("catnip") and likes_catnip and not req.has("catnip")
	var base: float = float(order["base_coins"]) * (1.0 + 0.15 * float(_shop_level - 1))
	if bool(order.get("is_featured", false)):
		base *= 1.10
	if bool(order.get("is_vip", false)):
		base *= 1.25

	var earned: int = 0
	var star_gain: int = 1
	var react := "happy"
	var msg := ""

	if has_disliked:
		react = "bury"
		earned = int(round(base * 0.35))
		star_gain = 1
		msg = "踩雷了！加了忌口食材，小猫嫌弃地【埋屎】… +%d 小鱼干" % earned
	elif matched == req.size() and extra_count == 0:
		if has_bonus_catnip:
			react = "catnip"
			earned = int(round(base * 1.75))
			star_gain = 3
			msg = "精准配餐 + 猫薄荷惊喜！小猫翻肚皮打滚！+%d 小鱼干！" % earned
		else:
			react = "happy"
			earned = int(round(base * 1.30))
			star_gain = 3
			msg = "大满足！精准还原菜谱，小猫呼噜炫光！+%d 小鱼干" % earned
	elif matched == req.size() and extra_count == 1:
		react = "confused"
		earned = int(round(base * 0.80))
		star_gain = 2
		msg = "主料对了，但多加了 1 样多余配料有点串味… +%d 小鱼干" % earned
	elif matched == req.size() and extra_count >= 2:
		react = "confused"
		earned = int(round(base * 0.55))
		star_gain = 1
		msg = "碗里塞了太多乱加的配料，小猫歪头迷惑… +%d 小鱼干" % earned
	elif matched > 0:
		react = "confused"
		earned = int(round(base * (0.60 if extra_count == 0 else 0.45)))
		star_gain = 2 if extra_count == 0 else 1
		msg = "少了点关键食材，小猫勉强吃了几口~ +%d 小鱼干" % earned
	else:
		react = "bury"
		earned = int(round(base * 0.30))
		star_gain = 1
		msg = "完全不是小猫想吃的菜呀… +%d 小鱼干" % earned

	_pending_eval = {
		"react": react,
		"earned": earned,
		"stars": star_gain,
		"msg": msg,
		"used_items": pending_used,
	}

	_stage.play_reaction("sniff")
	_board_tip.text = "小猫凑过去闻了闻……"
	_serve_anim = ServeAnim.SNIFF
	_serve_anim_timer = 0.45
	_refresh_shelf_buttons()


func _apply_serve_outcome() -> void:
	var react: String = str(_pending_eval.get("react", "happy"))
	var earned: int = int(_pending_eval.get("earned", 0))
	var star_gain: int = int(_pending_eval.get("stars", 1))
	var msg: String = str(_pending_eval.get("msg", ""))
	var used_map: Dictionary = _pending_eval.get("used_items", {}) as Dictionary
	for k in used_map.keys():
		var iid := str(k)
		_session_items_used[iid] = int(_session_items_used.get(iid, 0)) + int(used_map[k])

	_orders_served += 1
	_total_coins += earned
	_total_stars += star_gain
	_stage.play_reaction(react)
	_refresh_shelf_buttons()

	if react == "bury":
		MiniGameHelper.play_sfx_safe("cat_grumpy", -1.0, 0.06)
	elif react == "confused":
		MiniGameHelper.play_sfx_safe("cat_grumpy", -4.0, 0.12)
		MiniGameHelper.play_sfx_safe("coin_earn", -3.5, 0.05)
	elif react == "catnip":
		MiniGameHelper.play_sfx_safe("cat_happy", -1.0, 0.08)
		MiniGameHelper.play_sfx_safe("stage_sparkle", -2.0, 0.03)
	else:
		MiniGameHelper.play_sfx_safe("cat_happy", -2.0, 0.06)
		MiniGameHelper.play_sfx_safe("coin_earn", -3.0, 0.05)

	_board_tip.text = msg
	AudioManager.vibrate(28)
	_refresh_top_status()

	_serve_anim = ServeAnim.REACT
	_serve_anim_timer = 1.25


func _finish_shift() -> void:
	if _is_finishing:
		return
	_is_finishing = true
	_exiting = true
	_stop_squeeze()

	var res := MiniGameHelper.build_result(_context, _building_id)
	if _orders_served > 0:
		var tips: Dictionary = MiniGameHelper.compute_bonus_tips(_total_coins, _staff_profile, _is_festival)
		var stars: int = clampi(int(round(float(_total_stars) / float(_orders_served))), 1, 3)

		res.completed = true
		res.full_clear = (_orders_served >= _shift_orders.size())
		res.stars = stars
		res.staff_tip = int(tips["staff_tip"])
		res.festival_tip = int(tips["festival_tip"])
		res.coins_earned = _total_coins + res.staff_tip + res.festival_tip
		res.fish_used = 0 # P2-02：猫饭馆按真实食材走 items_used，绝不偷偷扣普通鲜鱼
		res.items_used = _session_items_used.duplicate(true)
		res.fever_duration_sec = 60.0 if (res.full_clear and stars >= 2) else (30.0 if res.full_clear else 0.0)
		MiniGameHelper.play_sfx_safe("stage_sparkle", -1.5, 0.02)

	MiniGameBridge.finish_minigame(res)
	queue_free()


func _on_back_pressed() -> void:
	if _is_finishing:
		return
	_is_finishing = true
	_exiting = true
	_stop_squeeze()
	MiniGameHelper.play_sfx_safe("ui_click")

	# 若正在嗅闻等待期间点退出，不计当前未完成的那一单；若已完成反应计分则正常计入已出餐部分
	var res := MiniGameHelper.build_result(_context, _building_id)
	if _orders_served > 0:
		var tips: Dictionary = MiniGameHelper.compute_bonus_tips(_total_coins, _staff_profile, _is_festival)
		res.completed = true
		res.full_clear = false
		res.stars = clampi(int(round(float(_total_stars) / float(_orders_served))), 1, 2)
		res.staff_tip = int(tips["staff_tip"])
		res.festival_tip = int(tips["festival_tip"])
		res.coins_earned = _total_coins + res.staff_tip + res.festival_tip
		res.fish_used = 0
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


func _apply_food_button_icons() -> void:
	var pairs: Array[Array] = [
		[_salmon_btn, "res://assets/textures/food/food_salmon.png"],
		[_chicken_btn, "res://assets/textures/food/food_chicken.png"],
		[_duck_btn, "res://assets/textures/food/food_duck.png"],
		[_pumpkin_btn, "res://assets/textures/food/food_pumpkin.png"],
	]
	for pair in pairs:
		var btn: Button = pair[0]
		var path: String = pair[1]
		var icon_tex := StorybookUI.load_icon(path, 42)
		if icon_tex != null:
			btn.icon = icon_tex


func _refresh_shelf_buttons() -> void:
	var specs: Array[Array] = [
		[_salmon_btn, "salmon", "三文鱼"],
		[_chicken_btn, "chicken", "鸡胸肉"],
		[_duck_btn, "duck", "鸭肉"],
		[_pumpkin_btn, "pumpkin", "蒸南瓜"],
		[_yolk_btn, "egg_yolk", "熟蛋黄"],
		[_catnip_btn, "catnip", "猫薄荷"],
	]
	for sp in specs:
		var btn: Button = sp[0]
		var iid: String = str(sp[1])
		var cn: String = str(sp[2])
		var av: int = _get_avail(iid)
		if av > 0:
			btn.text = "%s ×%d" % [cn, av]
			btn.disabled = false
		else:
			btn.text = "%s (缺货)" % cn
			btn.disabled = true


func _refresh_top_status() -> void:
	_status_label.text = "鲜食猫饭馆 Lv.%d | 顾客 %d/%d\n已出餐: %d | 本局: +%d 小鱼干" % [
		_shop_level, mini(_order_idx + 1, _shift_orders.size()), _shift_orders.size(), _orders_served, _total_coins
	]

	var parts: Array[String] = []
	if _is_vip:
		parts.append("★ VIP 探店：完整服务 3 位客人且 ≥2★ 赢取额外大奖")
	if _is_festival:
		parts.append("海滨鱼干节 · 额外小费")
	if bool(_staff_profile.get("has_staff", false)):
		var tag: String = str(_staff_profile.get("summary_tag", ""))
		if int(_stage.get("chops_required")) == 1:
			tag += " · 切肉1刀完成"
		parts.append(tag)
	if parts.is_empty():
		_info_banner.visible = false
	else:
		_info_banner.visible = true
		_info_banner.text = "  |  ".join(parts)
