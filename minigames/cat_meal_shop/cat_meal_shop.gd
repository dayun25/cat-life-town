extends Control

## 鲜食猫饭馆完整玩法控制器（3 位顾客一局、滑动切肉、长按挤猫条、炫饭/埋屎/猫薄荷彩蛋）

const ORDERS_POOL: Array[Dictionary] = [
	{
		"species": "cat_ragdoll",
		"quote": "本喵最近掉毛好烦，要美毛的！千万别放胡萝卜！",
		"hint": "需要: 三文鱼 + 蛋黄 | 忌口: 胡萝卜",
		"required": ["salmon", "egg_yolk"],
		"disliked": ["carrot"],
		"likes_catnip": false,
		"base_coins": 75,
	},
	{
		"species": "cat_orange",
		"quote": "我要发腮长肉肉！来点鸡胸肉和南瓜，再来口猫条！",
		"hint": "需要: 鸡胸肉 + 南瓜 + 挤猫条",
		"required": ["chicken", "pumpkin", "cat_strip"],
		"disliked": [],
		"likes_catnip": true,
		"base_coins": 80,
	},
	{
		"species": "cat_calico",
		"quote": "听说你们家有好东西~ 鸭肉配点冻干，最好撒点猫薄荷！",
		"hint": "需要: 鸭肉 + 冻干 | 惊喜: 猫薄荷",
		"required": ["duck", "freeze_dried"],
		"disliked": ["carrot"],
		"likes_catnip": true,
		"base_coins": 85,
	},
	{
		"species": "cat_bsh",
		"quote": "天气有点燥，来碗鸭肉配蒸南瓜降降火吧~",
		"hint": "需要: 鸭肉 + 南瓜",
		"required": ["duck", "pumpkin"],
		"disliked": ["carrot"],
		"likes_catnip": false,
		"base_coins": 70,
	},
	{
		"species": "cat_ash",
		"quote": "就要三文鱼和冻干！讨厌一切橙色硬硬的蔬菜！",
		"hint": "需要: 三文鱼 + 冻干 | 忌口: 胡萝卜",
		"required": ["salmon", "freeze_dried"],
		"disliked": ["carrot"],
		"likes_catnip": true,
		"base_coins": 80,
	},
]

var _context: MiniGameContext
var _shift_orders: Array[Dictionary] = []
var _order_idx: int = 0
var _bowl_items: Array[String] = []
var _total_coins: int = 0
var _total_stars: int = 0
var _is_busy: bool = false
var _is_squeezing: bool = false
var _squeeze_t: float = 0.0

@onready var _stage: Control = $RootVBox/MainRow/StagePanel/CatMealStage
@onready var _status_label: Label = $RootVBox/TopBar/StatusLabel
@onready var _quote_label: Label = $RootVBox/MainRow/StagePanel/OrderBubble/VBox/QuoteLabel
@onready var _hint_label: Label = $RootVBox/MainRow/StagePanel/OrderBubble/VBox/HintLabel
@onready var _board_tip: Label = $RootVBox/MainRow/StagePanel/BoardTipLabel
@onready var _squeeze_btn: Button = $RootVBox/MainRow/ShelfPanel/ShelfVBox/TopRow/SqueezeBtn
@onready var _serve_btn: Button = $RootVBox/MainRow/ShelfPanel/ShelfVBox/ActionRow/ServeBtn
@onready var _clear_btn: Button = $RootVBox/MainRow/ShelfPanel/ShelfVBox/ActionRow/ClearBtn
@onready var _back_btn: Button = $RootVBox/TopBar/BackBtn


func _ready() -> void:
	SafeAreaHelper.apply_to_control($RootVBox, $RootVBox.offset_left, $RootVBox.offset_top, $RootVBox.offset_right, $RootVBox.offset_bottom)
	_stage.meat_chopped.connect(_on_meat_chopped)
	_back_btn.pressed.connect(_on_back_pressed)
	_clear_btn.pressed.connect(_on_clear_pressed)
	_serve_btn.pressed.connect(_on_serve_pressed)

	$RootVBox/MainRow/ShelfPanel/ShelfVBox/MeatRow/SalmonBtn.pressed.connect(func(): _select_meat("salmon", "三文鱼"))
	$RootVBox/MainRow/ShelfPanel/ShelfVBox/MeatRow/ChickenBtn.pressed.connect(func(): _select_meat("chicken", "鸡胸肉"))
	$RootVBox/MainRow/ShelfPanel/ShelfVBox/MeatRow/DuckBtn.pressed.connect(func(): _select_meat("duck", "鸭肉"))

	$RootVBox/MainRow/ShelfPanel/ShelfVBox/SideRow/PumpkinBtn.pressed.connect(func(): _add_bowl_item("pumpkin", "蒸南瓜"))
	$RootVBox/MainRow/ShelfPanel/ShelfVBox/SideRow/YolkBtn.pressed.connect(func(): _add_bowl_item("egg_yolk", "熟蛋黄"))
	$RootVBox/MainRow/ShelfPanel/ShelfVBox/SideRow/CarrotBtn.pressed.connect(func(): _add_bowl_item("carrot", "胡萝卜"))

	_apply_food_button_icons()
	StorybookUI.style_cta_button(_back_btn, "wood", 16)
	StorybookUI.style_cta_button(_clear_btn, "cream", 18)
	StorybookUI.style_cta_button(_serve_btn, "coral", 20)
	_serve_btn.icon = StorybookUI.load_icon("res://assets/textures/ui/icon_bell_serve.png", 44)
	StorybookUI.style_cta_button(_squeeze_btn, "gold", 16)
	StorybookUI.style_cta_button($RootVBox/MainRow/ShelfPanel/ShelfVBox/TopRow/CatnipBtn, "mint", 16)

	$RootVBox/MainRow/ShelfPanel/ShelfVBox/TopRow/FreezeBtn.pressed.connect(func(): _add_bowl_item("freeze_dried", "冻干碎"))
	$RootVBox/MainRow/ShelfPanel/ShelfVBox/TopRow/CatnipBtn.pressed.connect(func(): _add_bowl_item("catnip", "猫薄荷"))

	_squeeze_btn.button_down.connect(func():
		if not _is_busy and not _bowl_items.has("cat_strip"):
			_is_squeezing = true
			_squeeze_t = 0.0
	)
	_squeeze_btn.button_up.connect(func():
		_is_squeezing = false
		_stage.squeeze_progress = 0.0
	)


func start_with_context(ctx: MiniGameContext) -> void:
	_context = ctx
	_total_coins = 0
	_total_stars = 0
	_order_idx = 0

	var pool := ORDERS_POOL.duplicate()
	pool.shuffle()
	_shift_orders = [pool[0], pool[1], pool[2]]
	_load_current_order()


func _process(delta: float) -> void:
	if _is_squeezing and not _is_busy:
		_squeeze_t += delta / 0.55
		_stage.squeeze_progress = clampf(_squeeze_t, 0.0, 1.0)
		if _squeeze_t >= 1.0:
			_is_squeezing = false
			_stage.squeeze_progress = 0.0
			_add_bowl_item("cat_strip", "肉泥猫条")
			Input.vibrate_handheld(25)


func _load_current_order() -> void:
	_is_busy = false
	_bowl_items.clear()
	_stage.clear_stage()
	var order: Dictionary = _shift_orders[_order_idx]
	var sp: SpeciesData = ResidentManager.species_catalog.get(order["species"])
	_stage.set_customer(sp)
	_quote_label.text = "「%s」" % order["quote"]
	_hint_label.text = order["hint"]
	_board_tip.text = "提示：点右侧主肉放上砧板，手指划 2 刀自动入碗！"
	_refresh_top_status()


func _select_meat(meat_id: String, meat_cn: String) -> void:
	if _is_busy:
		return
	AudioManager.play_sfx("ui_click")
	_stage.put_meat_on_board(meat_id)
	_board_tip.text = "在左侧木砧板上滑动手指切「%s」（划 2 刀）！" % meat_cn


func _on_meat_chopped(meat_id: String) -> void:
	_add_bowl_item(meat_id, "切丁肉")
	_board_tip.text = "切好啦！已自动落入猫碗，继续加辅料或摇铃上菜~"


func _add_bowl_item(item_id: String, item_cn: String) -> void:
	if _is_busy:
		return
	if not _bowl_items.has(item_id):
		_bowl_items.append(item_id)
		_stage.set_bowl_items(_bowl_items)
		AudioManager.play_sfx("bowl_plop", -2.0, 0.08)
		Input.vibrate_handheld(12)
		_board_tip.text = "已加入「%s」！" % item_cn


func _on_clear_pressed() -> void:
	if _is_busy:
		return
	AudioManager.play_sfx("ui_click")
	_bowl_items.clear()
	_stage.clear_stage()
	_board_tip.text = "已清空猫碗，可以重新拼配~"


func _on_serve_pressed() -> void:
	if _is_busy:
		return
	if _bowl_items.is_empty():
		_board_tip.text = "碗还是空的，先放点食材吧！"
		return

	_is_busy = true
	var order: Dictionary = _shift_orders[_order_idx]
	var has_disliked := false
	for bad in order["disliked"]:
		if _bowl_items.has(bad):
			has_disliked = true
			break

	var matched: int = 0
	var req: Array = order["required"]
	for r in req:
		if _bowl_items.has(r):
			matched += 1

	var has_catnip := _bowl_items.has("catnip")
	var base: float = float(order["base_coins"]) * (1.0 + 0.15 * float((_context.building_level if _context else 1) - 1))
	var earned: int = 0
	var react := "happy"
	var msg := ""

	# 先嗅闻 0.45 秒制造期待感
	_stage.play_reaction("sniff")
	_board_tip.text = "小猫凑过去闻了闻……"
	await get_tree().create_timer(0.45).timeout

	if has_disliked:
		react = "bury"
		earned = int(round(base * 0.4))
		_total_stars += 1
		msg = "踩雷了！小猫嫌弃地做了【埋屎】动作… 保底 +%d 小鱼干" % earned
	elif matched == req.size() and has_catnip and order["likes_catnip"]:
		react = "catnip"
		earned = int(round(base * 2.0))
		_total_stars += 3
		msg = "猫薄荷大惊喜！小猫当场翻肚皮打滚！+%d 小鱼干 (x2.0!)" % earned
	elif matched == req.size():
		react = "happy"
		earned = int(round(base * 1.3))
		_total_stars += 3
		msg = "大满足！小猫呼噜呼噜炫光猫饭！+%d 小鱼干" % earned
	else:
		react = "happy"
		earned = int(round(base * 0.9))
		_total_stars += 2
		msg = "还不错，小猫勉强吃光了~ +%d 小鱼干" % earned

	_total_coins += earned
	_stage.play_reaction(react)
	if react == "bury":
		AudioManager.play_sfx("cat_grumpy", -1.0, 0.06)
	elif react == "catnip":
		AudioManager.play_sfx("cat_happy", -1.0, 0.08)
		AudioManager.play_sfx("stage_sparkle", -2.0, 0.03)
	else:
		AudioManager.play_sfx("cat_happy", -2.0, 0.06)
		AudioManager.play_sfx("coin_earn", -3.0, 0.05)
	_board_tip.text = msg
	Input.vibrate_handheld(30)
	_refresh_top_status()

	await get_tree().create_timer(1.45).timeout
	_order_idx += 1
	if _order_idx < _shift_orders.size():
		_load_current_order()
	else:
		_finish_shift()


func _finish_shift() -> void:
	AudioManager.play_sfx("stage_sparkle", -1.5, 0.02)
	var res := MiniGameResult.new()
	res.building_id = _context.building_id if _context else "shop_cat_meal"
	res.completed = true
	res.stars = clampi(int(round(float(_total_stars) / 3.0)), 1, 3)
	res.coins_earned = _total_coins
	res.fish_used = mini(3, EconomyManager.fish)
	res.fever_duration_sec = 60.0
	GameManager.show_toast("猫饭馆本轮营业完成！共赚 +%d 小鱼干，开启 60 秒热潮 x2！" % _total_coins)
	MiniGameBridge.finish_minigame(res)
	queue_free()


func _on_back_pressed() -> void:
	var res := MiniGameResult.new()
	res.building_id = _context.building_id if _context else "shop_cat_meal"
	res.completed = _total_coins > 0
	res.coins_earned = _total_coins
	res.stars = 1 if _total_coins > 0 else 0
	MiniGameBridge.finish_minigame(res)
	queue_free()


func _apply_food_button_icons() -> void:
	var pairs: Array[Array] = [
		[$RootVBox/MainRow/ShelfPanel/ShelfVBox/MeatRow/SalmonBtn, "res://assets/textures/food/food_salmon.png"],
		[$RootVBox/MainRow/ShelfPanel/ShelfVBox/MeatRow/ChickenBtn, "res://assets/textures/food/food_chicken.png"],
		[$RootVBox/MainRow/ShelfPanel/ShelfVBox/MeatRow/DuckBtn, "res://assets/textures/food/food_duck.png"],
		[$RootVBox/MainRow/ShelfPanel/ShelfVBox/SideRow/PumpkinBtn, "res://assets/textures/food/food_pumpkin.png"],
	]
	for pair in pairs:
		var btn: Button = pair[0]
		var path: String = pair[1]
		if ResourceLoader.exists(path):
			var img := (load(path) as Texture2D).get_image()
			if img != null:
				img.resize(52, 52, Image.INTERPOLATE_LANCZOS)
				btn.icon = ImageTexture.create_from_image(img)


func _refresh_top_status() -> void:
	_status_label.text = "鲜食猫饭馆 | 顾客 %d/%d\n本局: +%d 小鱼干 | 鲜鱼: %d" % [
		mini(_order_idx + 1, _shift_orders.size()), _shift_orders.size(), _total_coins, EconomyManager.fish
	]
