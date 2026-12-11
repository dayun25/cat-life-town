extends Control

## 小镇原料仓库面板（竖屏 9:16 暖绘本弹窗）
## 展示 8 种核心食材库存进度、上游产区、快捷采收提示与当前柔性缺货状态。

signal closed()

const SHORT_GLYPHS: Dictionary = {
	"fish_common": "鱼",
	"salmon": "鲑",
	"pumpkin": "瓜",
	"catnip": "草",
	"chicken": "鸡",
	"duck": "鸭",
	"egg_yolk": "蛋",
	"bone_prime": "骨",
}

var _subtitle_label: Label
var _status_panel: PanelContainer
var _status_label: Label
var _cards_vbox: VBoxContainer
var _cooldown_refresh_accum: float = 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_refresh_content()
	if InventoryManager != null and not InventoryManager.inventory_changed.is_connected(_refresh_content):
		InventoryManager.inventory_changed.connect(_refresh_content)
	if GameManager != null and not GameManager.building_shortage_changed.is_connected(_on_shortage_changed):
		GameManager.building_shortage_changed.connect(_on_shortage_changed)


func _exit_tree() -> void:
	if InventoryManager != null and InventoryManager.inventory_changed.is_connected(_refresh_content):
		InventoryManager.inventory_changed.disconnect(_refresh_content)
	if GameManager != null and GameManager.building_shortage_changed.is_connected(_on_shortage_changed):
		GameManager.building_shortage_changed.disconnect(_on_shortage_changed)


func _process(delta: float) -> void:
	if GameManager != null and not GameManager.harvest_cooldowns.is_empty():
		_cooldown_refresh_accum += delta
		if _cooldown_refresh_accum >= 1.0:
			_cooldown_refresh_accum = 0.0
			_refresh_content()


func _on_shortage_changed(_building_id: String, _missing_item_name: String) -> void:
	_refresh_content()


func _build_ui() -> void:
	# 半透明暖棕遮罩背景（点击空白处关闭）
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color("#3A2719", 0.58)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(_on_backdrop_input)
	add_child(backdrop)

	# 竖屏居中限宽安全区容器
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(margin)
	SafeAreaHelper.apply_to_control(margin, 28.0, 96.0, -28.0, -96.0, 960.0)

	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_CREAM, StorybookUI.COL_INK, 3, 26, 22.0, 20.0, 6)
	)
	margin.add_child(card)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 14)
	card.add_child(root_vbox)

	# 顶部标题与关闭按钮
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	root_vbox.add_child(header)

	var title_vbox := VBoxContainer.new()
	title_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vbox.add_theme_constant_override("separation", 4)
	header.add_child(title_vbox)

	var title_lbl := Label.new()
	title_lbl.text = "小镇原料仓库"
	title_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK)
	title_lbl.add_theme_font_size_override("font_size", 34)
	title_vbox.add_child(title_lbl)

	_subtitle_label = Label.new()
	_subtitle_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_subtitle_label.add_theme_font_size_override("font_size", 20)
	title_vbox.add_child(_subtitle_label)

	var close_btn := Button.new()
	close_btn.text = "关闭"
	close_btn.custom_minimum_size = Vector2(130.0, 62.0)
	close_btn.add_theme_font_size_override("font_size", 24)
	StorybookUI.style_cta_button(close_btn, "wood", 16)
	close_btn.pressed.connect(_close_panel)
	header.add_child(close_btn)

	# 供应链与缺货提醒横幅
	_status_panel = PanelContainer.new()
	_status_panel.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_CREAM_SOFT, StorybookUI.COL_WOOD, 2, 16, 16.0, 12.0, 2)
	)
	root_vbox.add_child(_status_panel)

	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 20)
	_status_panel.add_child(_status_label)

	# 8 种食材滚动列表
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vbox.add_child(scroll)

	_cards_vbox = VBoxContainer.new()
	_cards_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards_vbox.add_theme_constant_override("separation", 12)
	scroll.add_child(_cards_vbox)


func _refresh_content() -> void:
	if _subtitle_label == null or _status_label == null or _cards_vbox == null:
		return
	if InventoryManager == null:
		return

	var total_cnt: int = InventoryManager.get_total_count()
	var total_cap: int = InventoryManager.get_max_total_capacity()
	_subtitle_label.text = "当前总库存：%d / %d  ·  单品仓储上限 %d" % [
		total_cnt, total_cap, InventoryManager.capacity
	]

	_refresh_status_banner()

	for child in _cards_vbox.get_children():
		child.queue_free()

	var catalog: Array[Dictionary] = InventoryManager.get_catalog()
	for entry in catalog:
		_cards_vbox.add_child(_build_ingredient_card(entry))


func _refresh_status_banner() -> void:
	if GameManager == null or GameManager.building_shortages.is_empty():
		_status_panel.add_theme_stylebox_override(
			"panel",
			StorybookUI.make_panel_box(Color("#EAF5EC"), StorybookUI.COL_MINT_DARK, 2, 16, 16.0, 12.0, 2)
		)
		_status_label.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK)
		_status_label.text = "供应链运转顺畅！各餐饮店铺原料充足，正以 100% 满额营业中~"
		return

	var alerts: Array[String] = []
	for bid_key in GameManager.building_shortages.keys():
		var bid: String = str(bid_key)
		var text: String = str(GameManager.building_shortages[bid_key])
		var shop_name: String = bid
		if GameManager.building_catalog.has(bid):
			var b_data: BuildingData = GameManager.building_catalog[bid] as BuildingData
			if b_data != null:
				shop_name = b_data.display_name
		alerts.append("%s（%s）" % [shop_name, text])

	_status_panel.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#FDEAE6"), StorybookUI.COL_DANGER_DARK, 2, 16, 16.0, 12.0, 2)
	)
	_status_label.add_theme_color_override("font_color", StorybookUI.COL_DANGER_DARK)
	_status_label.text = "柔性缺货提醒：%s — 店铺将自动切换简餐（收益 35%%），快去对应产区补货吧！" % "、".join(alerts)


func _build_ingredient_card(entry: Dictionary) -> Control:
	var item_id: String = str(entry.get("id", ""))
	var item_name: String = str(entry.get("name", item_id))
	var category: String = str(entry.get("category", "原料"))
	var source_bid: String = str(entry.get("source_building_id", ""))
	var source_name: String = str(entry.get("source_name", "小镇产区"))
	var accent_col: Color = entry.get("color", StorybookUI.COL_GOLD) as Color
	var icon_path: String = str(entry.get("icon_path", ""))
	var harvest_hint: String = str(entry.get("harvest_hint", "前往上游产区获取"))

	var count: int = InventoryManager.get_count(item_id)
	var cap: int = InventoryManager.capacity
	var is_empty: bool = count <= 0
	var is_low: bool = count > 0 and count <= 2

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var card_bg: Color = Color("#FFF4F1") if is_empty else Color("#FFFDF8")
	var card_border: Color = StorybookUI.COL_DANGER if is_empty else StorybookUI.COL_WOOD_LIGHT
	card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(card_bg, card_border, 2, 18, 16.0, 12.0, 2)
	)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)

	# 左侧食材徽章（优先显示绘本食材图标，否则显示暖色圆形单字徽章）
	var badge := PanelContainer.new()
	badge.custom_minimum_size = Vector2(82.0, 82.0)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(accent_col.lightened(0.35), StorybookUI.COL_INK, 2, 20, 8.0, 8.0, 2)
	)
	row.add_child(badge)

	var icon_tex: Texture2D = StorybookUI.load_icon(icon_path, 58) if not icon_path.is_empty() else null
	if icon_tex != null:
		var icon_rect := TextureRect.new()
		icon_rect.texture = icon_tex
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.custom_minimum_size = Vector2(58.0, 58.0)
		badge.add_child(icon_rect)
	else:
		var glyph_lbl := Label.new()
		glyph_lbl.text = str(SHORT_GLYPHS.get(item_id, item_name.substr(0, 1)))
		glyph_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		glyph_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		glyph_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK)
		glyph_lbl.add_theme_font_size_override("font_size", 32)
		badge.add_child(glyph_lbl)

	# 右侧库存进度与产区信息
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 6)
	row.add_child(info)

	var top_line := HBoxContainer.new()
	top_line.add_theme_constant_override("separation", 8)
	info.add_child(top_line)

	var name_lbl := Label.new()
	name_lbl.text = item_name
	name_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK)
	name_lbl.add_theme_font_size_override("font_size", 25)
	top_line.add_child(name_lbl)

	var cat_pill := Label.new()
	cat_pill.text = category
	cat_pill.add_theme_color_override("font_color", StorybookUI.COL_INK)
	cat_pill.add_theme_font_size_override("font_size", 16)
	cat_pill.add_theme_stylebox_override(
		"normal",
		StorybookUI.make_panel_box(accent_col.lightened(0.42), StorybookUI.COL_WOOD, 1, 10, 8.0, 2.0, 0)
	)
	cat_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_line.add_child(cat_pill)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_line.add_child(spacer)

	var count_lbl := Label.new()
	count_lbl.text = "%d / %d" % [count, cap]
	count_lbl.add_theme_font_size_override("font_size", 24)
	if is_empty:
		count_lbl.add_theme_color_override("font_color", StorybookUI.COL_DANGER_DARK)
	elif is_low:
		count_lbl.add_theme_color_override("font_color", StorybookUI.COL_CORAL_DARK)
	else:
		count_lbl.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK)
	top_line.add_child(count_lbl)

	# 库存进度条
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = float(maxi(1, cap))
	bar.value = float(count)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0.0, 18.0)

	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = StorybookUI.COL_CREAM_DARK
	bg_sb.border_color = StorybookUI.COL_INK
	bg_sb.set_border_width_all(2)
	bg_sb.set_corner_radius_all(9)
	bar.add_theme_stylebox_override("background", bg_sb)

	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = StorybookUI.COL_DANGER if is_empty else accent_col
	fill_sb.border_color = StorybookUI.COL_INK
	fill_sb.set_border_width_all(2)
	fill_sb.set_corner_radius_all(8)
	bar.add_theme_stylebox_override("fill", fill_sb)
	info.add_child(bar)

	# 上游产区 + 快捷采收提示行
	var bottom_line := HBoxContainer.new()
	bottom_line.add_theme_constant_override("separation", 10)
	info.add_child(bottom_line)

	var source_lbl := Label.new()
	source_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	source_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	source_lbl.text = "产区：%s · %s" % [source_name, harvest_hint]
	source_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	source_lbl.add_theme_font_size_override("font_size", 18)
	bottom_line.add_child(source_lbl)

	if _is_harvestable_producer_placed(source_bid):
		var cd: float = GameManager.get_harvest_cooldown(source_bid)
		var harvest_btn := Button.new()
		harvest_btn.custom_minimum_size = Vector2(124.0, 44.0)
		harvest_btn.add_theme_font_size_override("font_size", 18)
		if cd > 0.0:
			harvest_btn.text = "%ds 冷却" % int(ceil(cd))
			harvest_btn.disabled = true
		else:
			harvest_btn.text = "快捷手收"
			StorybookUI.style_cta_button(harvest_btn, "mint", 12)
			harvest_btn.pressed.connect(_on_quick_harvest_pressed.bind(source_bid))
		bottom_line.add_child(harvest_btn)

	return card


func _is_harvestable_producer_placed(building_id: String) -> bool:
	if GameManager == null:
		return false
	if building_id != "producer_garden" and building_id != "producer_supply_dock":
		return false
	for entry in GameManager.placed_buildings:
		if str(entry.get("building_id", "")) == building_id:
			return true
	return false


func _on_quick_harvest_pressed(building_id: String) -> void:
	if GameManager == null:
		return
	var res: Dictionary = GameManager.harvest_producer(building_id)
	var msg: String = str(res.get("message", ""))
	if bool(res.get("ok", false)):
		if AudioManager != null:
			AudioManager.play_sfx("coin_earn", -2.0, 0.05)
	else:
		if AudioManager != null:
			AudioManager.play_sfx("ui_click")
	if not msg.is_empty():
		GameManager.show_toast(msg)
	_refresh_content()


func _on_backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_close_panel()


func _close_panel() -> void:
	if AudioManager != null:
		AudioManager.play_sfx("ui_click")
	closed.emit()
	queue_free()
