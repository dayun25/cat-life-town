class_name RecipeBookPanel
extends Control

## 店铺菜谱研发树与口碑星级面板（竖屏 9:16 暖绘本弹窗）
## 支持从 BuildingInspectorPopup 定向进入指定店铺标签页，研发 17 道递进菜谱、切换「今日主打」并查看 1★–5★ 口碑进度。

signal closed()

const ICON_FAME_STAR := "res://assets/textures/ui/icon_fame_star.png"
const ICON_COIN_FISH := "res://assets/textures/ui/icon_coin_fish.png"

var _selected_shop_id: String = "shop_cat_meal"
var _built: bool = false
var _closing: bool = false

# Header widgets
var _subtitle_label: Label
var _tab_buttons: Dictionary = {} # shop_id: String -> Button

# District lock note banner (for shop_dog_bbq when dog_park not unlocked)
var _lock_notice_panel: PanelContainer
var _lock_notice_label: Label

# Reputation & multiplier card widgets
var _rep_shop_label: Label
var _rep_stars_label: Label
var _rep_mult_label: Label
var _rep_progress_bar: ProgressBar
var _rep_progress_label: Label
var _rep_breakdown_label: Label

# Scrollable recipes list
var _recipes_vbox: VBoxContainer


func setup(initial_shop_id: String = "shop_cat_meal") -> void:
	var valid_ids: Array[String] = RecipeCatalog.get_shop_ids()
	if valid_ids.has(initial_shop_id):
		_selected_shop_id = initial_shop_id
	else:
		_selected_shop_id = "shop_cat_meal"
	if _built:
		_refresh_content()


func select_shop(shop_id: String) -> void:
	var valid_ids: Array[String] = RecipeCatalog.get_shop_ids()
	if not valid_ids.has(shop_id):
		return
	if _selected_shop_id == shop_id and _built:
		return
	_selected_shop_id = shop_id
	if _built:
		_refresh_content()


func get_selected_shop_id() -> String:
	return _selected_shop_id


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_built = true
	_connect_signals()
	_refresh_content()
	modulate.a = 0.0
	var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(self, "modulate:a", 1.0, 0.14)


func _exit_tree() -> void:
	_disconnect_signals()


func _connect_signals() -> void:
	if RecipeManager != null and not RecipeManager.recipes_updated.is_connected(_on_external_updated):
		RecipeManager.recipes_updated.connect(_on_external_updated)
	if EconomyManager != null and not EconomyManager.resources_changed.is_connected(_on_resources_changed):
		EconomyManager.resources_changed.connect(_on_resources_changed)
	if InventoryManager != null and not InventoryManager.inventory_changed.is_connected(_on_external_updated):
		InventoryManager.inventory_changed.connect(_on_external_updated)
	if GameManager != null and not GameManager.shop_level_changed.is_connected(_on_shop_level_changed):
		GameManager.shop_level_changed.connect(_on_shop_level_changed)


func _disconnect_signals() -> void:
	if RecipeManager != null and RecipeManager.recipes_updated.is_connected(_on_external_updated):
		RecipeManager.recipes_updated.disconnect(_on_external_updated)
	if EconomyManager != null and EconomyManager.resources_changed.is_connected(_on_resources_changed):
		EconomyManager.resources_changed.disconnect(_on_resources_changed)
	if InventoryManager != null and InventoryManager.inventory_changed.is_connected(_on_external_updated):
		InventoryManager.inventory_changed.disconnect(_on_external_updated)
	if GameManager != null and GameManager.shop_level_changed.is_connected(_on_shop_level_changed):
		GameManager.shop_level_changed.disconnect(_on_shop_level_changed)


func _on_external_updated() -> void:
	if _built and not _closing:
		_refresh_content()


func _on_resources_changed(_coins: int, _fish: int, _fame: int) -> void:
	if _built and not _closing:
		_refresh_content()


func _on_shop_level_changed(_building_id: String, _new_level: int) -> void:
	if _built and not _closing:
		_refresh_content()


func _is_dog_park_unlocked() -> bool:
	if GameManager == null:
		return false
	return GameManager.unlocked_districts.has("dog_park")


func _build_ui() -> void:
	# 1. 半透明暖棕遮罩背景（点击空白处关闭）
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color("#3A2719", 0.58)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(_on_backdrop_input)
	add_child(backdrop)

	# 2. 竖屏安全区居中限宽容器（最大宽度 960px）
	var margin := MarginContainer.new()
	margin.name = "SafeMargin"
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(margin)
	SafeAreaHelper.apply_to_control(margin, 26.0, 86.0, -26.0, -86.0, 960.0)

	# 3. 暖绘本主卡片
	var card := PanelContainer.new()
	card.name = "RecipeBookCard"
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_CREAM, StorybookUI.COL_INK, 4, 26, 20.0, 18.0, 8)
	)
	margin.add_child(card)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 12)
	card.add_child(root_vbox)

	# 头部标题栏
	_build_header(root_vbox)

	# 4 店铺标签切换行
	_build_shop_tabs(root_vbox)

	# 汪汪区未解锁温和提示条（仅查看 shop_dog_bbq 且未解锁 dog_park 时显示）
	_lock_notice_panel = PanelContainer.new()
	_lock_notice_panel.name = "DogParkLockNotice"
	_lock_notice_panel.visible = false
	_lock_notice_panel.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#F6E9D5"), StorybookUI.COL_WOOD, 2, 14, 14.0, 8.0, 0)
	)
	root_vbox.add_child(_lock_notice_panel)

	_lock_notice_label = Label.new()
	_lock_notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lock_notice_label.text = "🔒 汪汪公园区尚未解锁：修复东侧断桥后即可建造汪汪大骨头烧烤摊，当前可先预览菜谱树~"
	_lock_notice_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_lock_notice_label.add_theme_font_size_override("font_size", 18)
	_lock_notice_panel.add_child(_lock_notice_label)

	# 店铺口碑与总倍率卡片
	_build_reputation_card(root_vbox)

	# 菜谱列表滚动区
	var scroll := ScrollContainer.new()
	scroll.name = "RecipeScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vbox.add_child(scroll)

	_recipes_vbox = VBoxContainer.new()
	_recipes_vbox.name = "RecipesVBox"
	_recipes_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_recipes_vbox.add_theme_constant_override("separation", 12)
	scroll.add_child(_recipes_vbox)


func _build_header(parent: VBoxContainer) -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	parent.add_child(header)

	var title_vbox := VBoxContainer.new()
	title_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vbox.add_theme_constant_override("separation", 3)
	header.add_child(title_vbox)

	var title_lbl := Label.new()
	title_lbl.text = "菜谱研发与店铺口碑"
	title_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK)
	title_lbl.add_theme_font_size_override("font_size", 34)
	title_vbox.add_child(title_lbl)

	_subtitle_label = Label.new()
	_subtitle_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_subtitle_label.add_theme_font_size_override("font_size", 19)
	title_vbox.add_child(_subtitle_label)

	var close_btn := Button.new()
	close_btn.name = "CloseButton"
	close_btn.text = "关闭"
	close_btn.custom_minimum_size = Vector2(120.0, 58.0)
	close_btn.add_theme_font_size_override("font_size", 24)
	StorybookUI.style_cta_button(close_btn, "wood", 16)
	close_btn.pressed.connect(_close_panel)
	header.add_child(close_btn)


func _build_shop_tabs(parent: VBoxContainer) -> void:
	var tab_row := HBoxContainer.new()
	tab_row.name = "ShopTabsRow"
	tab_row.add_theme_constant_override("separation", 8)
	parent.add_child(tab_row)

	_tab_buttons.clear()
	for sid in RecipeCatalog.get_shop_ids():
		var tab_btn := Button.new()
		tab_btn.name = "Tab_%s" % sid
		tab_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab_btn.custom_minimum_size = Vector2(0.0, 56.0)
		tab_btn.add_theme_font_size_override("font_size", 21)
		tab_btn.pressed.connect(_on_shop_tab_pressed.bind(sid))
		tab_row.add_child(tab_btn)
		_tab_buttons[sid] = tab_btn


func _build_reputation_card(parent: VBoxContainer) -> void:
	var rep_card := PanelContainer.new()
	rep_card.name = "ReputationCard"
	rep_card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#FFF1D4"), StorybookUI.COL_INK, 3, 20, 18.0, 14.0, 4)
	)
	parent.add_child(rep_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	rep_card.add_child(vbox)

	# 顶部行：店铺名 + 星级 + 总倍率徽章
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(top_row)

	var star_tex: Texture2D = StorybookUI.load_icon(ICON_FAME_STAR, 36)
	if star_tex != null:
		var star_icon := TextureRect.new()
		star_icon.texture = star_tex
		star_icon.custom_minimum_size = Vector2(36.0, 36.0)
		star_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		top_row.add_child(star_icon)

	var name_star_vbox := VBoxContainer.new()
	name_star_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_star_vbox.add_theme_constant_override("separation", 2)
	top_row.add_child(name_star_vbox)

	_rep_shop_label = Label.new()
	_rep_shop_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_rep_shop_label.add_theme_font_size_override("font_size", 25)
	name_star_vbox.add_child(_rep_shop_label)

	_rep_stars_label = Label.new()
	_rep_stars_label.add_theme_color_override("font_color", StorybookUI.COL_GOLD_DARK)
	_rep_stars_label.add_theme_font_size_override("font_size", 24)
	name_star_vbox.add_child(_rep_stars_label)

	var mult_pill := PanelContainer.new()
	mult_pill.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_GOLD, StorybookUI.COL_INK, 2, 14, 12.0, 6.0, 0)
	)
	top_row.add_child(mult_pill)

	_rep_mult_label = Label.new()
	_rep_mult_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_rep_mult_label.add_theme_font_size_override("font_size", 21)
	mult_pill.add_child(_rep_mult_label)

	# 中部行：星级进度条
	_rep_progress_bar = ProgressBar.new()
	_rep_progress_bar.show_percentage = false
	_rep_progress_bar.custom_minimum_size = Vector2(0.0, 22.0)
	_rep_progress_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var pb_bg := StyleBoxFlat.new()
	pb_bg.bg_color = Color("#E7D6BC")
	pb_bg.border_color = StorybookUI.COL_INK
	pb_bg.set_border_width_all(2)
	pb_bg.set_corner_radius_all(11)

	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = StorybookUI.COL_GOLD
	pb_fill.border_color = StorybookUI.COL_INK
	pb_fill.set_border_width_all(2)
	pb_fill.set_corner_radius_all(9)

	_rep_progress_bar.add_theme_stylebox_override("background", pb_bg)
	_rep_progress_bar.add_theme_stylebox_override("fill", pb_fill)
	vbox.add_child(_rep_progress_bar)

	_rep_progress_label = Label.new()
	_rep_progress_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rep_progress_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_rep_progress_label.add_theme_font_size_override("font_size", 18)
	vbox.add_child(_rep_progress_label)

	_rep_breakdown_label = Label.new()
	_rep_breakdown_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rep_breakdown_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_rep_breakdown_label.add_theme_font_size_override("font_size", 18)
	vbox.add_child(_rep_breakdown_label)


func _refresh_content() -> void:
	if not _built:
		return

	var total_all: int = RecipeCatalog.get_all_recipes().size()
	var unlocked_all: int = RecipeManager.get_unlocked_count() if RecipeManager != null else 0
	var coins_now: int = EconomyManager.coins if EconomyManager != null else 0
	_subtitle_label.text = "全镇已研发 %d / %d 道菜谱  ·  当前小鱼干 %d" % [unlocked_all, total_all, coins_now]

	_refresh_shop_tabs()
	_refresh_reputation_card()
	_refresh_recipe_cards()


func _refresh_shop_tabs() -> void:
	var dog_unlocked: bool = _is_dog_park_unlocked()
	for sid in RecipeCatalog.get_shop_ids():
		var btn: Button = _tab_buttons.get(sid) as Button
		if btn == null:
			continue
		var short_name: String = RecipeCatalog.get_shop_short_name(sid)
		var is_locked_dog: bool = sid == "shop_dog_bbq" and not dog_unlocked
		btn.text = "🔒 %s" % short_name if is_locked_dog else short_name
		var is_active: bool = sid == _selected_shop_id
		if is_active:
			StorybookUI.style_cta_button(btn, "coral", 14)
			btn.modulate = Color(1.0, 1.0, 1.0, 0.92 if is_locked_dog else 1.0)
		elif is_locked_dog:
			StorybookUI.style_cta_button(btn, "wood", 14)
			btn.modulate = Color(0.86, 0.82, 0.78, 0.78)
		else:
			StorybookUI.style_cta_button(btn, "cream", 14)
			btn.modulate = Color.WHITE

	_lock_notice_panel.visible = (_selected_shop_id == "shop_dog_bbq" and not dog_unlocked)


func _refresh_reputation_card() -> void:
	var shop_name: String = RecipeCatalog.get_shop_display_name(_selected_shop_id)
	var shop_lv: int = GameManager.get_shop_level(_selected_shop_id) if GameManager != null else 1
	var shop_total: int = RecipeCatalog.get_recipes_for_shop(_selected_shop_id).size()
	var shop_unlocked: int = RecipeManager.get_unlocked_count(_selected_shop_id) if RecipeManager != null else 0

	_rep_shop_label.text = "%s  Lv.%d（%d/%d 菜谱）" % [shop_name, shop_lv, shop_unlocked, shop_total]

	var prog: Dictionary = (
		RecipeManager.get_shop_reputation_progress(_selected_shop_id)
		if RecipeManager != null
		else {"stars": 1, "points": 0, "next_threshold": 30, "is_max": false, "progress_ratio": 0.0}
	)
	var stars: int = int(prog.get("stars", 1))
	var pts: int = int(prog.get("points", 0))
	var next_th: int = int(prog.get("next_threshold", 30))
	var is_max: bool = bool(prog.get("is_max", false))
	var ratio: float = float(prog.get("progress_ratio", 0.0))

	_rep_stars_label.text = "%s  口碑 %d★" % [_format_stars(stars), stars]

	var breakdown: Dictionary = (
		RecipeManager.get_shop_multiplier_breakdown(_selected_shop_id)
		if RecipeManager != null
		else {"recipe_bonus": 0.0, "featured_bonus": 0.0, "reputation_bonus": 0.0, "total_multiplier": 1.0}
	)
	var total_mult: float = float(breakdown.get("total_multiplier", 1.0))
	_rep_mult_label.text = "菜谱与口碑总倍率 ×%.2f" % total_mult

	_rep_progress_bar.min_value = 0.0
	_rep_progress_bar.max_value = 100.0
	_rep_progress_bar.value = ratio * 100.0

	if is_max:
		_rep_progress_label.text = "✨ 已达成最高口碑 5★（口碑值 %d）· 亲手营业与研发菜谱均可积累店铺口碑！" % pts
	else:
		var remain: int = maxi(0, next_th - pts)
		_rep_progress_label.text = "口碑值 %d / %d（距 %d★ 还差 %d 点 · 进店手操与研发菜谱均可提升）" % [
			pts, next_th, stars + 1, remain
		]

	var recipe_pct: int = int(round(float(breakdown.get("recipe_bonus", 0.0)) * 100.0))
	var feat_pct: int = int(round(float(breakdown.get("featured_bonus", 0.0)) * 100.0))
	var rep_pct: int = int(round(float(breakdown.get("reputation_bonus", 0.0)) * 100.0))
	_rep_breakdown_label.text = "倍率构成：菜谱 +%d%%  ·  今日主打 +%d%%  ·  口碑星级 +%d%%（上限 ×%.1f）" % [
		recipe_pct, feat_pct, rep_pct, RecipeManager.MAX_RECIPE_MULTIPLIER if RecipeManager != null else 2.5
	]


func _refresh_recipe_cards() -> void:
	for child in _recipes_vbox.get_children():
		child.queue_free()

	var recipes: Array[Dictionary] = RecipeCatalog.get_recipes_for_shop(_selected_shop_id)
	for entry in recipes:
		_recipes_vbox.add_child(_build_recipe_card(entry))


func _build_recipe_card(entry: Dictionary) -> Control:
	var recipe_id: String = str(entry.get("id", ""))
	var shop_id: String = str(entry.get("shop_id", _selected_shop_id))
	var recipe_name: String = str(entry.get("name", recipe_id))
	var price: int = int(entry.get("price", 0))
	var bonus: float = float(entry.get("bonus", 0.0))
	var bonus_pct: int = int(round(bonus * 100.0))
	var req_lv: int = maxi(1, int(entry.get("req_lv", 1)))
	var cost_coins: int = maxi(0, int(entry.get("cost_coins", 0)))
	var req_item: String = str(entry.get("req_item", ""))
	var req_qty: int = maxi(0, int(entry.get("req_qty", 0)))
	var desc_text: String = str(entry.get("desc", ""))

	var unlocked: bool = RecipeManager.is_unlocked(recipe_id) if RecipeManager != null else bool(entry.get("starter", false))
	var is_featured: bool = unlocked and RecipeManager != null and RecipeManager.get_featured_recipe(shop_id) == recipe_id
	var check: Dictionary = RecipeManager.can_research(recipe_id) if (RecipeManager != null and not unlocked) else {"ok": false, "reason": ""}
	var can_unlock: bool = bool(check.get("ok", false))
	var missing_reason: String = str(check.get("reason", ""))

	var card_bg: Color = Color("#FFFDF8")
	var card_border: Color = StorybookUI.COL_WOOD_LIGHT
	var border_w: int = 2
	if is_featured:
		card_bg = Color("#FFF5DC")
		card_border = StorybookUI.COL_GOLD_DARK
		border_w = 3
	elif unlocked:
		card_bg = Color("#F4FBF5")
		card_border = StorybookUI.COL_MINT
	elif can_unlock:
		card_bg = Color("#FFF8EE")
		card_border = StorybookUI.COL_CORAL
	else:
		card_bg = Color("#F7F0E3")
		card_border = StorybookUI.COL_WOOD_LIGHT

	var card := PanelContainer.new()
	card.name = "RecipeCard_%s" % recipe_id
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(card_bg, card_border, border_w, 18, 16.0, 12.0, 2)
	)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)

	# 左侧菜谱信息区
	var left_vbox := VBoxContainer.new()
	left_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vbox.add_theme_constant_override("separation", 6)
	row.add_child(left_vbox)

	# 第一行：菜名 + 售价标签 + 营业加成胶囊
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	left_vbox.add_child(title_row)

	var name_lbl := Label.new()
	name_lbl.text = recipe_name
	name_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK)
	name_lbl.add_theme_font_size_override("font_size", 24)
	title_row.add_child(name_lbl)

	title_row.add_child(_make_pill("售价 %d" % price, Color("#FCEFD2"), StorybookUI.COL_INK, StorybookUI.COL_WOOD))

	if bonus_pct > 0:
		var pill_bg: Color = Color("#DFF3E6") if unlocked else Color("#FFE6D8")
		var pill_bd: Color = StorybookUI.COL_MINT_DARK if unlocked else StorybookUI.COL_CORAL
		var pill_fg: Color = Color("#24633D") if unlocked else StorybookUI.COL_CORAL_DARK
		title_row.add_child(_make_pill("+%d%%" % bonus_pct, pill_bg, pill_fg, pill_bd))
	else:
		title_row.add_child(_make_pill("初始招牌", Color("#EFE3CD"), StorybookUI.COL_INK_SOFT, StorybookUI.COL_WOOD))

	# 第二行：绘本风味介绍
	if not desc_text.is_empty():
		var desc_lbl := Label.new()
		desc_lbl.text = desc_text
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
		desc_lbl.add_theme_font_size_override("font_size", 18)
		left_vbox.add_child(desc_lbl)

	# 第三行：状态或研发条件明细（店铺等级 + 小鱼干 + 食材库存）
	if unlocked:
		var status_lbl := Label.new()
		status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		status_lbl.add_theme_font_size_override("font_size", 18)
		if is_featured:
			status_lbl.text = "★ 当前「今日主打」：本店额外 +10% 营业倍率生效中！"
			status_lbl.add_theme_color_override("font_color", StorybookUI.COL_GOLD_DARK)
		else:
			status_lbl.text = "✓ 已研发解锁 · 可设为今日主打额外获得 +10% 加成"
			status_lbl.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK)
		left_vbox.add_child(status_lbl)
	else:
		var req_row := HBoxContainer.new()
		req_row.add_theme_constant_override("separation", 8)
		left_vbox.add_child(req_row)

		var cur_lv: int = GameManager.get_shop_level(shop_id) if GameManager != null else 1
		var lv_ok: bool = cur_lv >= req_lv
		req_row.add_child(_make_req_chip("店铺 Lv.%d" % req_lv, lv_ok))

		var cur_coins: int = EconomyManager.coins if EconomyManager != null else 0
		var coins_ok: bool = cur_coins >= cost_coins
		req_row.add_child(_make_req_chip("%d 小鱼干" % cost_coins, coins_ok))

		if not req_item.is_empty() and req_qty > 0:
			var cur_qty: int = InventoryManager.get_count(req_item) if InventoryManager != null else 0
			var item_name: String = (
				InventoryManager.get_item_display_name(req_item)
				if InventoryManager != null
				else req_item
			)
			var item_ok: bool = cur_qty >= req_qty
			req_row.add_child(_make_req_chip("%s %d/%d" % [item_name, cur_qty, req_qty], item_ok))

	# 右侧操作按钮区
	var right_vbox := VBoxContainer.new()
	right_vbox.custom_minimum_size = Vector2(204.0, 0.0)
	right_vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right_vbox.add_theme_constant_override("separation", 4)
	row.add_child(right_vbox)

	var cta_btn := Button.new()
	cta_btn.name = "ActionButton_%s" % recipe_id
	cta_btn.custom_minimum_size = Vector2(204.0, 58.0)
	cta_btn.add_theme_font_size_override("font_size", 20)

	if unlocked:
		if is_featured:
			cta_btn.text = "★ 今日主打 (+10%)"
			cta_btn.disabled = true
			StorybookUI.style_cta_button(cta_btn, "gold", 14)
		else:
			cta_btn.text = "设为今日主打"
			cta_btn.disabled = false
			StorybookUI.style_cta_button(cta_btn, "mint", 14)
			cta_btn.pressed.connect(_on_set_featured_pressed.bind(shop_id, recipe_id, recipe_name))
		right_vbox.add_child(cta_btn)
	else:
		if can_unlock:
			cta_btn.text = "研发解锁"
			cta_btn.disabled = false
			cta_btn.icon = StorybookUI.load_icon(ICON_COIN_FISH, 26)
			StorybookUI.style_cta_button(cta_btn, "coral", 14)
			cta_btn.pressed.connect(_on_research_pressed.bind(recipe_id))
			right_vbox.add_child(cta_btn)
		else:
			cta_btn.text = "研发解锁"
			cta_btn.disabled = true
			cta_btn.tooltip_text = missing_reason
			StorybookUI.style_cta_button(cta_btn, "cream", 14)
			right_vbox.add_child(cta_btn)

			if not missing_reason.is_empty():
				var reason_lbl := Label.new()
				reason_lbl.text = missing_reason
				reason_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				reason_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				reason_lbl.add_theme_color_override("font_color", StorybookUI.COL_DANGER_DARK)
				reason_lbl.add_theme_font_size_override("font_size", 16)
				right_vbox.add_child(reason_lbl)

	return card


func _make_pill(text_str: String, bg_col: Color, fg_col: Color, border_col: Color) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(bg_col, border_col, 2, 11, 9.0, 3.0, 0)
	)
	var lbl := Label.new()
	lbl.text = text_str
	lbl.add_theme_color_override("font_color", fg_col)
	lbl.add_theme_font_size_override("font_size", 17)
	pill.add_child(lbl)
	return pill


func _make_req_chip(text_str: String, is_met: bool) -> PanelContainer:
	var bg_col: Color = Color("#E4F5E9") if is_met else Color("#FDEAE6")
	var bd_col: Color = StorybookUI.COL_MINT_DARK if is_met else StorybookUI.COL_DANGER
	var fg_col: Color = Color("#24633D") if is_met else StorybookUI.COL_DANGER_DARK
	var prefix: String = "✓ " if is_met else "✗ "
	return _make_pill(prefix + text_str, bg_col, fg_col, bd_col)


func _format_stars(stars: int) -> String:
	var clamped: int = clampi(stars, 1, 5)
	var out: String = ""
	for i in range(5):
		out += "★" if i < clamped else "☆"
	return out


func _on_shop_tab_pressed(shop_id: String) -> void:
	if AudioManager != null:
		AudioManager.play_sfx("ui_click")
	select_shop(shop_id)


func _on_set_featured_pressed(shop_id: String, recipe_id: String, recipe_name: String) -> void:
	if RecipeManager == null:
		return
	if RecipeManager.set_featured_recipe(shop_id, recipe_id):
		if AudioManager != null:
			AudioManager.play_sfx("coin_earn", -3.0, 0.05)
		if GameManager != null:
			GameManager.show_toast("已将「%s」设为今日主打（+10%% 营业加成）！" % recipe_name)
		_refresh_content()


func _on_research_pressed(recipe_id: String) -> void:
	if RecipeManager == null:
		return
	var res: Dictionary = RecipeManager.research_recipe(recipe_id)
	if bool(res.get("ok", false)):
		var r_name: String = str(res.get("recipe_name", recipe_id))
		var new_mult: float = float(res.get("new_multiplier", 1.0))
		if GameManager != null:
			GameManager.show_toast("研发成功！「%s」已加入菜单，店铺倍率提升至 ×%.2f！" % [r_name, new_mult])
	else:
		if AudioManager != null:
			AudioManager.play_sfx("cat_grumpy", -3.0, 0.05)
		var reason: String = str(res.get("reason", "暂无法研发"))
		if GameManager != null:
			GameManager.show_toast(reason)
	_refresh_content()


func _on_backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_close_panel()


func _close_panel() -> void:
	if _closing:
		return
	_closing = true
	if AudioManager != null:
		AudioManager.play_sfx("ui_click")
	closed.emit()
	queue_free()
