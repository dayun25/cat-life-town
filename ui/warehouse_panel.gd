extends Control

## 小镇原料仓库面板（竖屏 9:16 暖绘本弹窗）
## 展示 8 种核心食材库存进度、上游产区、快捷采收（按 instance_id 查询与调用）与当前柔性缺货状态。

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
var _scroll: ScrollContainer
var _cards_vbox: VBoxContainer
var _cooldown_refresh_accum: float = 0.0
var _closing: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_refresh_content()
	_connect_signals()
	if DisplayServer.get_name() != "headless":
		modulate.a = 0.0
		var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tw.tween_property(self, "modulate:a", 1.0, 0.14)


func _exit_tree() -> void:
	_disconnect_signals()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not _closing and StorybookUI.is_topmost_overlay(self):
		_close_panel()


func _unhandled_input(event: InputEvent) -> void:
	if _closing or not StorybookUI.is_topmost_overlay(self):
		return
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo and (event as InputEventKey).keycode == KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		_close_panel()


func _connect_signals() -> void:
	if InventoryManager != null and not InventoryManager.inventory_changed.is_connected(_refresh_content):
		InventoryManager.inventory_changed.connect(_refresh_content)
	if GameManager != null:
		if not GameManager.building_shortage_changed.is_connected(_on_shortage_changed):
			GameManager.building_shortage_changed.connect(_on_shortage_changed)
		if not GameManager.building_registered.is_connected(_on_building_registered):
			GameManager.building_registered.connect(_on_building_registered)
	if SynergyManager != null and not SynergyManager.synergies_updated.is_connected(_refresh_content):
		SynergyManager.synergies_updated.connect(_refresh_content)


func _disconnect_signals() -> void:
	if InventoryManager != null and InventoryManager.inventory_changed.is_connected(_refresh_content):
		InventoryManager.inventory_changed.disconnect(_refresh_content)
	if GameManager != null:
		if GameManager.building_shortage_changed.is_connected(_on_shortage_changed):
			GameManager.building_shortage_changed.disconnect(_on_shortage_changed)
		if GameManager.building_registered.is_connected(_on_building_registered):
			GameManager.building_registered.disconnect(_on_building_registered)
	if SynergyManager != null and SynergyManager.synergies_updated.is_connected(_refresh_content):
		SynergyManager.synergies_updated.disconnect(_refresh_content)


func _process(delta: float) -> void:
	if _closing:
		return
	if GameManager != null and not GameManager.harvest_cooldowns.is_empty():
		_cooldown_refresh_accum += delta
		if _cooldown_refresh_accum >= 1.0:
			_cooldown_refresh_accum = 0.0
			_refresh_content()


func _on_shortage_changed(_target_id: String, _missing_item_name: String) -> void:
	if not _closing:
		_refresh_content()


func _on_building_registered(_entry: Dictionary) -> void:
	if not _closing:
		_refresh_content()


func _build_ui() -> void:
	# 半透明暖棕遮罩背景（点击空白处关闭，拦截穿透）
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color("#3A2719", 0.58)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(_on_backdrop_input)
	add_child(backdrop)

	# 竖屏居中限宽安全区容器
	var margin := MarginContainer.new()
	margin.name = "SafeMargin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(margin)
	SafeAreaHelper.apply_to_control(margin, 24.0, 76.0, -24.0, -76.0, 960.0)

	var card := PanelContainer.new()
	card.name = "WarehouseCard"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_CREAM, StorybookUI.COL_INK, 3, 26, 20.0, 18.0, 6)
	)
	margin.add_child(card)

	var root_vbox := VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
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
	title_lbl.add_theme_font_size_override("font_size", 36)
	title_vbox.add_child(title_lbl)

	_subtitle_label = Label.new()
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_subtitle_label.add_theme_font_size_override("font_size", 22)
	title_vbox.add_child(_subtitle_label)

	var close_btn := Button.new()
	close_btn.name = "CloseButton"
	close_btn.text = "关闭"
	close_btn.custom_minimum_size = Vector2(132.0, 76.0)
	close_btn.add_theme_font_size_override("font_size", 26)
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
	_status_label.add_theme_font_size_override("font_size", 22)
	_status_panel.add_child(_status_label)

	# 8 种食材滚动列表
	_scroll = ScrollContainer.new()
	_scroll.name = "WarehouseScroll"
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vbox.add_child(_scroll)

	_cards_vbox = VBoxContainer.new()
	_cards_vbox.name = "WarehouseCardsVBox"
	_cards_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards_vbox.add_theme_constant_override("separation", 12)
	_scroll.add_child(_cards_vbox)


func _refresh_content() -> void:
	if _subtitle_label == null or _status_label == null or _cards_vbox == null:
		return
	if InventoryManager == null:
		return

	var prev_scroll_y: int = _scroll.scroll_vertical if _scroll != null else 0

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

	if _scroll != null and prev_scroll_y > 0:
		_scroll.set_deferred("scroll_vertical", prev_scroll_y)


func _resolve_instance_display_name(target_id: String) -> String:
	if GameManager == null:
		return target_id
	var matched_bid: String = ""
	var branch_iids: Array[String] = []
	for entry in GameManager.placed_buildings:
		var e_bid: String = str(entry.get("building_id", ""))
		var e_iid: String = str(entry.get("instance_id", ""))
		if e_iid.is_empty():
			e_iid = e_bid
		if e_iid == target_id:
			matched_bid = e_bid
			break
	var lookup_bid: String = matched_bid if not matched_bid.is_empty() else target_id
	var base_name: String = lookup_bid
	if GameManager.building_catalog.has(lookup_bid):
		var b_data: BuildingData = GameManager.building_catalog[lookup_bid] as BuildingData
		if b_data != null and not b_data.display_name.is_empty():
			base_name = b_data.display_name
	if not matched_bid.is_empty():
		for entry in GameManager.placed_buildings:
			if str(entry.get("building_id", "")) == matched_bid:
				var e_iid: String = str(entry.get("instance_id", ""))
				if e_iid.is_empty():
					e_iid = matched_bid
				if not branch_iids.has(e_iid):
					branch_iids.append(e_iid)
		if branch_iids.size() > 1:
			var idx: int = branch_iids.find(target_id)
			if idx >= 0:
				return "%s #%d" % [base_name, idx + 1]
	return base_name


func _refresh_status_banner() -> void:
	if GameManager == null or GameManager.building_shortages.is_empty():
		_status_panel.add_theme_stylebox_override(
			"panel",
			StorybookUI.make_panel_box(Color("#EAF5EC"), StorybookUI.COL_MINT_DARK, 2, 16, 16.0, 11.0, 2)
		)
		_status_label.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK)
		_status_label.text = "供应链运转顺畅！各餐饮店铺原料充足，正以 100% 满额营业中~"
		return

	var alerts: Array[String] = []
	for target_key in GameManager.building_shortages.keys():
		var tid: String = str(target_key)
		var text: String = str(GameManager.building_shortages[target_key])
		var shop_name: String = _resolve_instance_display_name(tid)
		alerts.append("%s（%s）" % [shop_name, text])

	_status_panel.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#FDEAE6"), StorybookUI.COL_DANGER_DARK, 2, 16, 16.0, 11.0, 2)
	)
	_status_label.add_theme_color_override("font_color", StorybookUI.COL_DANGER_DARK)
	_status_label.text = "柔性缺货提醒：%s — 店铺已自动切换简餐（收益 35%%），快去对应产区补货吧！" % "、".join(alerts)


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
	card.name = "ItemCard_%s" % item_id
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var card_bg: Color = Color("#FFF4F1") if is_empty else Color("#FFFDF8")
	var card_border: Color = StorybookUI.COL_DANGER_DARK if is_empty else StorybookUI.COL_WOOD_LIGHT
	card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(card_bg, card_border, 2, 18, 14.0, 12.0, 2)
	)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)

	# 左侧食材徽章
	var badge := PanelContainer.new()
	badge.custom_minimum_size = Vector2(76.0, 76.0)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(accent_col.lightened(0.35), StorybookUI.COL_INK, 2, 18, 6.0, 6.0, 2)
	)
	row.add_child(badge)

	var icon_tex: Texture2D = StorybookUI.load_icon(icon_path, 54) if not icon_path.is_empty() else null
	if icon_tex != null:
		var icon_rect := TextureRect.new()
		icon_rect.texture = icon_tex
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.custom_minimum_size = Vector2(54.0, 54.0)
		badge.add_child(icon_rect)
	else:
		var glyph_lbl := Label.new()
		glyph_lbl.text = str(SHORT_GLYPHS.get(item_id, item_name.substr(0, 1)))
		glyph_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		glyph_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		glyph_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK)
		glyph_lbl.add_theme_font_size_override("font_size", 30)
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
	name_lbl.add_theme_font_size_override("font_size", 26)
	top_line.add_child(name_lbl)

	var cat_pill := Label.new()
	cat_pill.text = category
	cat_pill.add_theme_color_override("font_color", StorybookUI.COL_INK)
	cat_pill.add_theme_font_size_override("font_size", 20)
	cat_pill.add_theme_stylebox_override(
		"normal",
		StorybookUI.make_panel_box(accent_col.lightened(0.42), StorybookUI.COL_WOOD, 1, 10, 8.0, 3.0, 0)
	)
	cat_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_line.add_child(cat_pill)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_line.add_child(spacer)

	var count_lbl := Label.new()
	count_lbl.text = "%d / %d" % [count, cap]
	count_lbl.add_theme_font_size_override("font_size", 25)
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
	bar.custom_minimum_size = Vector2(0.0, 16.0)

	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = StorybookUI.COL_CREAM_DARK
	bg_sb.border_color = StorybookUI.COL_INK
	bg_sb.set_border_width_all(2)
	bg_sb.set_corner_radius_all(8)
	bar.add_theme_stylebox_override("background", bg_sb)

	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = StorybookUI.COL_DANGER if is_empty else accent_col
	fill_sb.border_color = StorybookUI.COL_INK
	fill_sb.set_border_width_all(2)
	fill_sb.set_corner_radius_all(7)
	bar.add_theme_stylebox_override("fill", fill_sb)
	info.add_child(bar)

	# 上游产区 + 按 instance_id 快捷采收按钮
	var bottom_line := HBoxContainer.new()
	bottom_line.add_theme_constant_override("separation", 10)
	info.add_child(bottom_line)

	var source_lbl := Label.new()
	source_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	source_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	source_lbl.text = "产区：%s · %s" % [source_name, harvest_hint]
	source_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	source_lbl.add_theme_font_size_override("font_size", 22)
	bottom_line.add_child(source_lbl)

	if source_bid == "producer_garden" or source_bid == "producer_supply_dock":
		var placed_iids: Array[String] = _get_placed_instance_ids(source_bid)
		if not placed_iids.is_empty():
			var ready_iids: Array[String] = []
			var min_cd: float = INF
			for iid in placed_iids:
				var cd: float = GameManager.get_harvest_cooldown(iid) if GameManager != null else 0.0
				if cd <= 0.0:
					ready_iids.append(iid)
				elif cd < min_cd:
					min_cd = cd

			var harvest_btn := Button.new()
			harvest_btn.name = "QuickHarvestBtn_%s" % item_id
			harvest_btn.custom_minimum_size = Vector2(168.0, 72.0)
			harvest_btn.add_theme_font_size_override("font_size", 22)
			if not ready_iids.is_empty():
				harvest_btn.text = "快捷手收" if ready_iids.size() == 1 else "快捷手收 (%d)" % ready_iids.size()
				harvest_btn.disabled = false
				StorybookUI.style_cta_button(harvest_btn, "mint", 12)
				harvest_btn.pressed.connect(_on_quick_harvest_pressed.bind(ready_iids[0]))
			else:
				harvest_btn.text = "%ds 冷却" % int(ceil(min_cd))
				harvest_btn.disabled = true
				StorybookUI.style_cta_button(harvest_btn, "cream", 12)
			bottom_line.add_child(harvest_btn)

	return card


func _get_placed_instance_ids(building_id: String) -> Array[String]:
	var out: Array[String] = []
	if GameManager == null:
		return out
	for entry in GameManager.placed_buildings:
		if str(entry.get("building_id", "")) == building_id:
			var iid: String = str(entry.get("instance_id", ""))
			if iid.is_empty():
				iid = building_id
			if not out.has(iid):
				out.append(iid)
	return out


func _on_quick_harvest_pressed(instance_id: String) -> void:
	if GameManager == null:
		return
	var res: Dictionary = GameManager.harvest_producer(instance_id)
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
			accept_event()
			_close_panel()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			accept_event()
			_close_panel()


func _close_panel() -> void:
	if _closing:
		return
	_closing = true
	if AudioManager != null:
		AudioManager.play_sfx("ui_click")
	closed.emit()
	queue_free()
