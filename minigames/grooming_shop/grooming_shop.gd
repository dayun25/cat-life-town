extends Control

## 蓬松洗护屋完整玩法控制器
## 整改要点：
## - P1-04：未完成救助退出返回 completed=false, full_clear=false；完成救助设 full_clear=true
## - P1-08：保存并回传 accessory_id（红领结/金铃铛/小花瓣/皇家皇冠）；流浪救助严格限定猫咪物种
## - P2-02：根据 RecipeManager & RecipeCatalog 开放洗护套餐（基础泡泡浴/猫薄荷SPA/樱花护理/皇家造型），按真实库存记录 items_used
## - P2-03：店员扩大洗护刷头半径 + 小费加成 + 展示值班信息
## - P2-05：保留治愈无失败流程，四阶段差异化触感反馈
## - P2-06：VIP 探店/海滨鱼干节演出与加成；不发重复结算 Toast
## - P3-07/P3-08：按住空格辅助轻扫洗护 + 1-4 选配饰 + 回车收编 + Esc 退出 + 高对比度按钮

const PACKAGE_SPECS: Dictionary = {
	"groom_bubble_bath": {"name": "基础泡泡浴", "theme": "bubble", "price": 70, "item_id": "", "item_qty": 0},
	"groom_catnip_spa": {"name": "猫薄荷SPA", "theme": "catnip", "price": 105, "item_id": "catnip", "item_qty": 1},
	"groom_sakura_fluff": {"name": "樱花护理", "theme": "sakura", "price": 145, "item_id": "egg_yolk", "item_qty": 1},
	"groom_royal_style": {"name": "皇家造型", "theme": "royal", "price": 200, "item_id": "catnip", "item_qty": 1},
}

var _context: MiniGameContext
var _building_id: String = "shop_grooming"
var _shop_level: int = 1
var _staff_profile: Dictionary = {}
var _is_vip: bool = false
var _is_festival: bool = false
var _initial_stock: Dictionary = {}

var _unlocked_packages: Array[String] = []
var _selected_package_id: String = "groom_bubble_bath"
var _featured_recipe_id: String = ""

var _stray_species: SpeciesData
var _selected_accessory: String = ""
var _finished_rescue: bool = false
var _is_finishing: bool = false
var _app_paused: bool = false
var _window_unfocused: bool = false

@onready var _stage: Control = $RootVBox/StagePanel/GroomingStage
@onready var _status_label: Label = $RootVBox/TopBar/StatusLabel
@onready var _info_banner: Label = $RootVBox/InfoBanner
@onready var _package_row: HBoxContainer = $RootVBox/PackageRow
@onready var _clean_bar: ProgressBar = $RootVBox/MeterRow/CleanBar
@onready var _fluff_bar: ProgressBar = $RootVBox/MeterRow/FluffBar
@onready var _tip_label: Label = $RootVBox/TipLabel
@onready var _step_row: HBoxContainer = $RootVBox/BottomStack/StepRow
@onready var _acc_row: HBoxContainer = $RootVBox/BottomStack/AccessoryRow
@onready var _bow_btn: Button = $RootVBox/BottomStack/AccessoryRow/BowBtn
@onready var _bell_btn: Button = $RootVBox/BottomStack/AccessoryRow/BellBtn
@onready var _flower_btn: Button = $RootVBox/BottomStack/AccessoryRow/FlowerBtn
@onready var _crown_btn: Button = $RootVBox/BottomStack/AccessoryRow/CrownBtn
@onready var _adopt_btn: Button = $RootVBox/BottomStack/AdoptBtn
@onready var _back_btn: Button = $RootVBox/TopBar/BackBtn


func _ready() -> void:
	SafeAreaHelper.apply_to_control($RootVBox, 20.0, 20.0, -20.0, -20.0)
	_back_btn.pressed.connect(_on_back_pressed)
	_stage.progress_updated.connect(_on_progress_updated)
	_stage.stage_completed.connect(_on_stage_completed)

	_bow_btn.pressed.connect(func(): _pick_accessory("bow", "红领结"))
	_bell_btn.pressed.connect(func(): _pick_accessory("bell", "金铃铛"))
	_flower_btn.pressed.connect(func(): _pick_accessory("flower", "小花瓣"))
	_crown_btn.pressed.connect(func(): _pick_accessory("crown", "皇家皇冠"))
	_adopt_btn.pressed.connect(_on_adopt_confirmed)

	MiniGameHelper.style_accessible_button(_back_btn, "wood", 16)
	MiniGameHelper.style_accessible_button(_bow_btn, "coral", 18)
	MiniGameHelper.style_accessible_button(_bell_btn, "gold", 18)
	MiniGameHelper.style_accessible_button(_flower_btn, "mint", 18)
	MiniGameHelper.style_accessible_button(_crown_btn, "gold", 18)
	MiniGameHelper.style_accessible_button(_adopt_btn, "mint", 20)
	_adopt_btn.icon = StorybookUI.load_icon("res://assets/textures/ui/icon_cat_paw.png", 38)

	if _context == null:
		start_with_context(null)


func start_with_context(ctx: MiniGameContext) -> void:
	_context = ctx
	_is_finishing = false
	_finished_rescue = false
	_selected_accessory = ""

	_building_id = MiniGameHelper.resolve_building_id(ctx, "shop_grooming")
	_shop_level = MiniGameHelper.resolve_building_level(ctx, _building_id)
	_staff_profile = MiniGameHelper.resolve_staff_profile(ctx, _building_id)
	_is_vip = MiniGameHelper.is_vip_shift(ctx, _building_id)
	_is_festival = MiniGameHelper.is_festival_shift(ctx)
	_initial_stock = MiniGameHelper.read_initial_stock(ctx)
	_featured_recipe_id = MiniGameHelper.get_featured_recipe_id("shop_grooming")

	var stray_id: String = _pick_cat_stray_id(ctx)
	_stray_species = ResidentManager.species_catalog.get(stray_id) as SpeciesData if ResidentManager != null else null

	_stage.set("brush_radius_mult", float(_staff_profile.get("forgive_mult", 1.0)))
	_stage.set("is_festival", _is_festival)
	_stage.set("is_vip", _is_vip)
	_stage.setup_stray(_stray_species)

	_setup_unlocked_packages()

	_step_row.visible = true
	_acc_row.visible = false
	_adopt_btn.visible = false
	_crown_btn.visible = _unlocked_packages.has("groom_royal_style")

	var cname := _stray_species.display_name if _stray_species else "流浪小猫"
	_status_label.text = "蓬松洗护屋 Lv.%d  |  救助「%s」" % [_shop_level, cname]
	_tip_label.text = "步骤 1/4：在「%s」身上滑动花洒打湿毛发~" % cname
	_highlight_step(0)
	_refresh_info_banner()


func _pick_cat_stray_id(ctx: MiniGameContext) -> String:
	if ctx != null and not ctx.target_species_id.is_empty() and ResidentManager != null and ResidentManager.species_catalog.has(ctx.target_species_id):
		var sp := ResidentManager.species_catalog.get(ctx.target_species_id) as SpeciesData
		if sp != null and sp.animal_group == "cat":
			return ctx.target_species_id
	if ResidentManager != null:
		var picked: String = ResidentManager.pick_next_stray_species_id()
		var sp := ResidentManager.species_catalog.get(picked) as SpeciesData
		if sp != null and sp.animal_group == "cat":
			return picked
		for key in ResidentManager.species_catalog.keys():
			var cand := ResidentManager.species_catalog[key] as SpeciesData
			if cand != null and cand.animal_group == "cat":
				return str(key)
	return "cat_orange"


func _setup_unlocked_packages() -> void:
	_unlocked_packages.clear()
	var list: Array[Dictionary] = MiniGameHelper.get_unlocked_shop_recipes("shop_grooming")
	for entry in list:
		var rid := str(entry.get("id", ""))
		if PACKAGE_SPECS.has(rid) and not _unlocked_packages.has(rid):
			_unlocked_packages.append(rid)
	if _unlocked_packages.is_empty():
		_unlocked_packages.append("groom_bubble_bath")

	# 默认优先选中主打或最高级且有库存的护理套餐，缺料则回退免费基础泡泡浴
	_selected_package_id = "groom_bubble_bath"
	if not _featured_recipe_id.is_empty() and _unlocked_packages.has(_featured_recipe_id) and _can_afford_package(_featured_recipe_id):
		_selected_package_id = _featured_recipe_id
	else:
		for i in range(_unlocked_packages.size() - 1, -1, -1):
			var pid: String = _unlocked_packages[i]
			if _can_afford_package(pid):
				_selected_package_id = pid
				break

	_apply_package_selection(_selected_package_id)
	_rebuild_package_buttons()


func _can_afford_package(pkg_id: String) -> bool:
	var spec: Dictionary = PACKAGE_SPECS.get(pkg_id, PACKAGE_SPECS["groom_bubble_bath"])
	var iid: String = str(spec["item_id"])
	var qty: int = int(spec["item_qty"])
	if iid.is_empty() or qty <= 0:
		return true
	return MiniGameHelper.get_virtual_count(_initial_stock, {}, 0, iid) >= qty


func _rebuild_package_buttons() -> void:
	for child in _package_row.get_children():
		child.queue_free()
	if _unlocked_packages.size() <= 1:
		_package_row.visible = false
		return
	_package_row.visible = true
	for pid in _unlocked_packages:
		var spec: Dictionary = PACKAGE_SPECS[pid]
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 70)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 19)
		var affordable: bool = _can_afford_package(pid)
		var iid: String = str(spec["item_id"])
		var label_txt: String = str(spec["name"])
		if not iid.is_empty():
			var cnt: int = MiniGameHelper.get_virtual_count(_initial_stock, {}, 0, iid)
			var cn: String = "薄荷" if iid == "catnip" else "蛋黄"
			label_txt += "(%s%d)" % [cn, cnt]
		if pid == _selected_package_id:
			label_txt = "★ " + label_txt
		btn.text = label_txt
		btn.disabled = not affordable
		MiniGameHelper.style_accessible_button(btn, "gold" if pid == _selected_package_id else "cream", 14)
		var captured_id := pid
		btn.pressed.connect(func():
			MiniGameHelper.play_sfx_safe("ui_click")
			_apply_package_selection(captured_id)
			_rebuild_package_buttons()
		)
		_package_row.add_child(btn)


func _apply_package_selection(pkg_id: String) -> void:
	_selected_package_id = pkg_id
	var spec: Dictionary = PACKAGE_SPECS.get(pkg_id, PACKAGE_SPECS["groom_bubble_bath"])
	if _stage.has_method("set_spa_theme"):
		_stage.call("set_spa_theme", str(spec["theme"]))


func _is_suspended() -> bool:
	return _app_paused or _window_unfocused


func _clear_transient_inputs() -> void:
	if _stage != null and _stage.has_method("set_key_sweeping"):
		_stage.call("set_key_sweeping", false)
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
		if ke.keycode == KEY_SPACE:
			if ke.pressed and not ke.echo:
				accept_event()
				_stage.call("set_key_sweeping", true)
			elif not ke.pressed:
				_stage.call("set_key_sweeping", false)
			return
		if not ke.pressed or ke.echo:
			return
		if _acc_row.visible:
			match ke.keycode:
				KEY_1:
					accept_event()
					_pick_accessory("bow", "红领结")
				KEY_2:
					accept_event()
					_pick_accessory("bell", "金铃铛")
				KEY_3:
					accept_event()
					_pick_accessory("flower", "小花瓣")
				KEY_4:
					if _crown_btn.visible:
						accept_event()
						_pick_accessory("crown", "皇家皇冠")
		elif _adopt_btn.visible and (ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER):
			accept_event()
			_on_adopt_confirmed()


func _on_progress_updated(clean_pct: float, fluff_pct: float) -> void:
	_clean_bar.value = clean_pct * 100.0
	_fluff_bar.value = fluff_pct * 100.0


func _on_stage_completed(finished_stage_idx: int) -> void:
	match finished_stage_idx:
		0:
			_tip_label.text = "步骤 2/4：涂上香波，在身上来回揉搓起泡~"
			_highlight_step(1)
		1:
			_tip_label.text = "步骤 3/4：滑动花洒冲净所有泡泡和泥点！"
			_highlight_step(2)
		2:
			_tip_label.text = "步骤 4/4：按住并滑动吹风机，把毛发吹蓬松！"
			_highlight_step(3)
		3:
			_stage.call("set_key_sweeping", false)
			_step_row.visible = false
			_acc_row.visible = true
			_package_row.visible = false
			_tip_label.text = "蓬松闪亮！选一件小配饰送给它（回小镇也会一直戴着哦~）"


func _pick_accessory(acc_id: String, acc_cn: String) -> void:
	MiniGameHelper.play_sfx_safe("cat_happy", -1.0, 0.06)
	MiniGameHelper.play_sfx_safe("stage_sparkle", -2.0, 0.03)
	_selected_accessory = acc_id
	_stage.set_accessory(acc_id)
	_acc_row.visible = false
	_adopt_btn.visible = true
	_finished_rescue = true
	var cname := _stray_species.display_name if _stray_species else "小猫"
	var base_price: int = _compute_service_coins()
	_adopt_btn.text = "欢迎「%s」入住！(+%d 小鱼干 · %s)" % [cname, base_price, acc_cn]
	_tip_label.text = "「%s」戴上%s后超级开心，决定留在你的猫咪小镇啦！" % [cname, acc_cn]


func _compute_service_coins() -> int:
	var spec: Dictionary = PACKAGE_SPECS.get(_selected_package_id, PACKAGE_SPECS["groom_bubble_bath"])
	var base: float = float(spec["price"]) * (1.0 + 0.12 * float(_shop_level - 1))
	if _selected_package_id == _featured_recipe_id:
		base *= 1.10
	if _is_vip:
		base *= 1.25
	return int(round(base))


func _on_adopt_confirmed() -> void:
	if _is_finishing:
		return
	_is_finishing = true
	MiniGameHelper.play_sfx_safe("coin_earn", -1.5, 0.04)

	var res := MiniGameHelper.build_result(_context, _building_id)
	var base_coins: int = _compute_service_coins()
	var tips: Dictionary = MiniGameHelper.compute_bonus_tips(base_coins, _staff_profile, _is_festival)

	res.completed = true
	res.full_clear = true
	res.stars = 3
	res.staff_tip = int(tips["staff_tip"])
	res.festival_tip = int(tips["festival_tip"])
	res.coins_earned = base_coins + res.staff_tip + res.festival_tip
	res.rescued_species_id = _stray_species.species_id if _stray_species else "cat_orange"
	res.accessory_id = _selected_accessory
	res.fever_duration_sec = 45.0

	var spec: Dictionary = PACKAGE_SPECS.get(_selected_package_id, PACKAGE_SPECS["groom_bubble_bath"])
	var iid: String = str(spec["item_id"])
	var qty: int = int(spec["item_qty"])
	if not iid.is_empty() and qty > 0 and _can_afford_package(_selected_package_id):
		res.items_used = {iid: qty}

	MiniGameBridge.finish_minigame(res)
	queue_free()


func _on_back_pressed() -> void:
	if _is_finishing:
		return
	MiniGameHelper.play_sfx_safe("ui_click")
	if _finished_rescue:
		_on_adopt_confirmed()
		return
	_is_finishing = true
	var res := MiniGameHelper.build_result(_context, _building_id)
	res.completed = false
	res.full_clear = false
	MiniGameBridge.finish_minigame(res)
	queue_free()


func _highlight_step(active_idx: int) -> void:
	for i in range(_step_row.get_child_count()):
		var lbl := _step_row.get_child(i) as Label
		if lbl == null:
			continue
		if i == active_idx:
			lbl.add_theme_color_override("font_color", Color("#C2441E"))
		elif i < active_idx:
			lbl.add_theme_color_override("font_color", Color("#2D7A4D"))
		else:
			lbl.add_theme_color_override("font_color", Color("#8C7A6B"))


func _refresh_info_banner() -> void:
	var parts: Array[String] = []
	if _is_vip:
		parts.append("★ VIP 探店评审：完成全套洗护并挑选配饰即可获胜")
	if _is_festival:
		parts.append("海滨鱼干节 · 额外小费")
	if bool(_staff_profile.get("has_staff", false)):
		parts.append(str(_staff_profile.get("summary_tag", "")) + " · 洗护范围扩大")
	if parts.is_empty():
		_info_banner.visible = false
	else:
		_info_banner.visible = true
		_info_banner.text = "  |  ".join(parts)
