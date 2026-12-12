class_name BuildingInspectorPopup
extends Control

## 建筑详情与策略经营面板（竖屏 9:16 暖绘本弹窗）
## 优先展示「收益 / 缺料 / 补货」与「驻店员工 / 操作」，支持折叠倍率与商圈明细；
## 等级 / 店员 / 热潮 / 短缺 / 采收均按 instance_id 查询调用，菜谱与商圈按 building_id。

signal enter_minigame_requested(building_node: Node2D)
signal harvest_requested(building_node: Node2D)
signal open_roster_requested()
signal open_recipe_book_requested(shop_id: String)
signal closed()

const BUILDING_TEXTURE_DIR := "res://assets/textures/buildings/"
const SPECIES_TEXTURE_DIR := "res://assets/textures/species/"
const ICON_BELL_SERVE := "res://assets/textures/ui/icon_bell_serve.png"
const ICON_COIN_FISH := "res://assets/textures/ui/icon_coin_fish.png"
const ICON_FRESH_FISH := "res://assets/textures/ui/icon_fresh_fish.png"
const ICON_CAT_PAW := "res://assets/textures/ui/icon_cat_paw.png"

const LEVEL_BONUS_STEP: float = 0.25

var _building_node: Node2D = null
var _built: bool = false
var _closing: bool = false
var _details_expanded: bool = false
var _live_tick_accum: float = 0.0

# Header widgets
var _thumb_rect: TextureRect
var _title_label: Label
var _category_pill: PanelContainer
var _category_label: Label
var _fever_header_pill: PanelContainer
var _fever_header_label: Label
var _close_btn: Button

# Supply / Shortage priority banner
var _supply_panel: PanelContainer
var _supply_label: Label
var _quick_restock_btn: Button
var _quick_restock_iid: String = ""

# Income & effect overview + collapsible details
var _total_mult_pill: PanelContainer
var _total_mult_label: Label
var _base_income_hbox: HFlowContainer
var _effective_income_label: Label
var _effect_desc_label: Label
var _details_toggle_btn: Button
var _details_vbox: VBoxContainer
var _level_bonus_label: Label
var _staff_bonus_label: Label
var _fever_detail_label: Label
var _synergy_header_label: Label
var _synergy_list_vbox: VBoxContainer

# Staff row widgets
var _staff_row_panel: PanelContainer
var _staff_avatar_rect: TextureRect
var _staff_name_label: Label
var _staff_desc_label: Label
var _switch_staff_btn: Button

# Action row widgets
var _upgrade_btn: Button
var _recipe_btn: Button
var _primary_cta_btn: Button
var _cozy_note_panel: PanelContainer
var _cozy_note_label: Label

var _scroll: ScrollContainer


func setup(b_node: Node2D) -> void:
	_building_node = b_node
	if _built:
		_refresh_view()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_built = true
	_connect_live_signals()
	_refresh_view()
	if DisplayServer.get_name() != "headless":
		modulate.a = 0.0
		var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tw.tween_property(self, "modulate:a", 1.0, 0.14)


func _exit_tree() -> void:
	_disconnect_live_signals()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not _closing and StorybookUI.is_topmost_overlay(self):
		_close_popup(true)


func _unhandled_input(event: InputEvent) -> void:
	if _closing or not StorybookUI.is_topmost_overlay(self):
		return
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo and (event as InputEventKey).keycode == KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		_close_popup(true)


func _process(delta: float) -> void:
	if not _built or _closing:
		return
	var b_data: BuildingData = _get_building_data()
	if b_data == null:
		return
	var iid: String = _get_instance_id(b_data.building_id)
	var needs_tick: bool = _get_fever_remaining(iid) > 0.0
	if not needs_tick and b_data.category == "producer" and is_instance_valid(GameManager):
		needs_tick = GameManager.get_harvest_cooldown(iid) > 0.0
	if not needs_tick and not _quick_restock_iid.is_empty() and is_instance_valid(GameManager):
		needs_tick = GameManager.get_harvest_cooldown(_quick_restock_iid) > 0.0
	if needs_tick:
		_live_tick_accum += delta
		if _live_tick_accum >= 1.0:
			_live_tick_accum = 0.0
			_refresh_view()


func _connect_live_signals() -> void:
	if is_instance_valid(EconomyManager) and not EconomyManager.resources_changed.is_connected(_on_resources_changed):
		EconomyManager.resources_changed.connect(_on_resources_changed)
	if is_instance_valid(InventoryManager) and not InventoryManager.inventory_changed.is_connected(_on_external_state_changed):
		InventoryManager.inventory_changed.connect(_on_external_state_changed)
	if is_instance_valid(GameManager):
		if not GameManager.shop_level_changed.is_connected(_on_shop_level_changed):
			GameManager.shop_level_changed.connect(_on_shop_level_changed)
		if not GameManager.fever_updated.is_connected(_on_fever_updated):
			GameManager.fever_updated.connect(_on_fever_updated)
		if not GameManager.building_shortage_changed.is_connected(_on_shortage_changed):
			GameManager.building_shortage_changed.connect(_on_shortage_changed)
	if is_instance_valid(ResidentManager):
		if not ResidentManager.staff_assignments_changed.is_connected(_on_external_state_changed):
			ResidentManager.staff_assignments_changed.connect(_on_external_state_changed)
		if ResidentManager.has_signal("resident_instances_changed") and not ResidentManager.resident_instances_changed.is_connected(_on_external_state_changed):
			ResidentManager.resident_instances_changed.connect(_on_external_state_changed)
	if is_instance_valid(SynergyManager) and not SynergyManager.synergies_updated.is_connected(_on_external_state_changed):
		SynergyManager.synergies_updated.connect(_on_external_state_changed)
	if is_instance_valid(RecipeManager) and not RecipeManager.recipes_updated.is_connected(_on_external_state_changed):
		RecipeManager.recipes_updated.connect(_on_external_state_changed)


func _disconnect_live_signals() -> void:
	if is_instance_valid(EconomyManager) and EconomyManager.resources_changed.is_connected(_on_resources_changed):
		EconomyManager.resources_changed.disconnect(_on_resources_changed)
	if is_instance_valid(InventoryManager) and InventoryManager.inventory_changed.is_connected(_on_external_state_changed):
		InventoryManager.inventory_changed.disconnect(_on_external_state_changed)
	if is_instance_valid(GameManager):
		if GameManager.shop_level_changed.is_connected(_on_shop_level_changed):
			GameManager.shop_level_changed.disconnect(_on_shop_level_changed)
		if GameManager.fever_updated.is_connected(_on_fever_updated):
			GameManager.fever_updated.disconnect(_on_fever_updated)
		if GameManager.building_shortage_changed.is_connected(_on_shortage_changed):
			GameManager.building_shortage_changed.disconnect(_on_shortage_changed)
	if is_instance_valid(ResidentManager):
		if ResidentManager.staff_assignments_changed.is_connected(_on_external_state_changed):
			ResidentManager.staff_assignments_changed.disconnect(_on_external_state_changed)
		if ResidentManager.has_signal("resident_instances_changed") and ResidentManager.resident_instances_changed.is_connected(_on_external_state_changed):
			ResidentManager.resident_instances_changed.disconnect(_on_external_state_changed)
	if is_instance_valid(SynergyManager) and SynergyManager.synergies_updated.is_connected(_on_external_state_changed):
		SynergyManager.synergies_updated.disconnect(_on_external_state_changed)
	if is_instance_valid(RecipeManager) and RecipeManager.recipes_updated.is_connected(_on_external_state_changed):
		RecipeManager.recipes_updated.disconnect(_on_external_state_changed)


func _on_resources_changed(_coins: int, _fish: int, _fame: int) -> void:
	if _built and not _closing:
		_refresh_view()


func _on_shop_level_changed(target_id: String, _new_level: int) -> void:
	if not _built or _closing:
		return
	var b_data: BuildingData = _get_building_data()
	if b_data == null:
		return
	var iid: String = _get_instance_id(b_data.building_id)
	if target_id == iid or target_id == b_data.building_id:
		_refresh_view()


func _on_fever_updated(target_id: String, _remaining_sec: float) -> void:
	if not _built or _closing:
		return
	var b_data: BuildingData = _get_building_data()
	if b_data == null:
		return
	var iid: String = _get_instance_id(b_data.building_id)
	if target_id == iid or target_id == b_data.building_id:
		_refresh_view()


func _on_shortage_changed(target_id: String, _missing_item_name: String) -> void:
	if not _built or _closing:
		return
	var b_data: BuildingData = _get_building_data()
	if b_data == null:
		return
	var iid: String = _get_instance_id(b_data.building_id)
	if target_id == iid or target_id == b_data.building_id:
		_refresh_view()


func _on_external_state_changed() -> void:
	if _built and not _closing:
		_refresh_view()


func _build_ui() -> void:
	# 半透明暖棕遮罩（点击空白处关闭弹窗，拦截底层地图点击）
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color("#3A2719", 0.58)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(_on_backdrop_input)
	add_child(backdrop)

	# 竖屏居中限宽安全区容器（最大宽度 940px）
	var safe_margin := MarginContainer.new()
	safe_margin.name = "SafeMargin"
	safe_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	safe_margin.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(safe_margin)
	SafeAreaHelper.apply_to_control(safe_margin, 24.0, 72.0, -24.0, -72.0, 940.0, 1280.0)

	# 主体暖绘本弹窗卡片
	var card := PanelContainer.new()
	card.name = "InspectorCard"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_CREAM, StorybookUI.COL_INK, 4, 28, 22.0, 20.0, 8)
	)
	safe_margin.add_child(card)

	var root_vbox := VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override("separation", 14)
	card.add_child(root_vbox)

	# 1. 顶部建筑头栏（固定不随正文滚出视口）
	_build_header_section(root_vbox)

	# 2. 中部可滚动内容区（短屏也不裁切）
	_scroll = ScrollContainer.new()
	_scroll.name = "InspectorScroll"
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vbox.add_child(_scroll)

	var body_vbox := VBoxContainer.new()
	body_vbox.name = "BodyVBox"
	body_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_vbox.add_theme_constant_override("separation", 14)
	_scroll.add_child(body_vbox)

	# 2a. 供货 / 缺料优先提醒条
	_build_supply_section(body_vbox)

	# 2b. 收益与功效摘要卡片 + 可折叠倍率/商圈明细
	_build_income_section(body_vbox)

	# 2c. 驻店员工卡片（仅 shop / producer 显示）
	_build_staff_section(body_vbox)

	# 3. 底部固定操作区（升级 + 菜谱 + 主行动按钮 / 功效说明）
	_build_action_section(root_vbox)


func _build_header_section(parent: VBoxContainer) -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	parent.add_child(header)

	# 建筑缩略图画框
	var thumb_frame := PanelContainer.new()
	thumb_frame.custom_minimum_size = Vector2(96.0, 96.0)
	thumb_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	thumb_frame.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_CREAM_SOFT, StorybookUI.COL_WOOD, 3, 18, 6.0, 6.0, 2)
	)
	header.add_child(thumb_frame)

	_thumb_rect = TextureRect.new()
	_thumb_rect.custom_minimum_size = Vector2(80.0, 80.0)
	_thumb_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_thumb_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb_frame.add_child(_thumb_rect)

	# 名称、等级与分类徽章
	var info_vbox := VBoxContainer.new()
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info_vbox.add_theme_constant_override("separation", 6)
	header.add_child(info_vbox)

	_title_label = Label.new()
	_title_label.name = "TitleLabel"
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_title_label.add_theme_font_size_override("font_size", 36)
	info_vbox.add_child(_title_label)

	var badges_row := HFlowContainer.new()
	badges_row.add_theme_constant_override("h_separation", 8)
	badges_row.add_theme_constant_override("v_separation", 4)
	info_vbox.add_child(badges_row)

	_category_pill = PanelContainer.new()
	_category_pill.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_CREAM_DARK, StorybookUI.COL_WOOD, 2, 12, 10.0, 4.0, 0)
	)
	badges_row.add_child(_category_pill)

	_category_label = Label.new()
	_category_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_category_label.add_theme_font_size_override("font_size", 22)
	_category_pill.add_child(_category_label)

	_fever_header_pill = PanelContainer.new()
	_fever_header_pill.visible = false
	_fever_header_pill.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#FFE3D3"), StorybookUI.COL_CORAL_DARK, 2, 12, 10.0, 4.0, 0)
	)
	badges_row.add_child(_fever_header_pill)

	_fever_header_label = Label.new()
	_fever_header_label.text = "🔥 热潮 ×2"
	_fever_header_label.add_theme_color_override("font_color", StorybookUI.COL_CORAL_DARK)
	_fever_header_label.add_theme_font_size_override("font_size", 22)
	_fever_header_pill.add_child(_fever_header_label)

	# 关闭按钮（移动端舒适触控尺寸）
	_close_btn = Button.new()
	_close_btn.name = "CloseButton"
	_close_btn.text = "关闭"
	_close_btn.custom_minimum_size = Vector2(128.0, 76.0)
	_close_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_close_btn.add_theme_font_size_override("font_size", 26)
	StorybookUI.style_cta_button(_close_btn, "wood", 16)
	_close_btn.pressed.connect(_close_popup)
	header.add_child(_close_btn)


func _build_supply_section(parent: VBoxContainer) -> void:
	_supply_panel = PanelContainer.new()
	_supply_panel.name = "SupplyBanner"
	_supply_panel.visible = false
	parent.add_child(_supply_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_supply_panel.add_child(hbox)

	_supply_label = Label.new()
	_supply_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_supply_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_supply_label.add_theme_font_size_override("font_size", 22)
	hbox.add_child(_supply_label)

	_quick_restock_btn = Button.new()
	_quick_restock_btn.name = "QuickRestockButton"
	_quick_restock_btn.visible = false
	_quick_restock_btn.custom_minimum_size = Vector2(168.0, 68.0)
	_quick_restock_btn.add_theme_font_size_override("font_size", 22)
	_quick_restock_btn.pressed.connect(_on_quick_restock_pressed)
	hbox.add_child(_quick_restock_btn)


func _build_income_section(parent: VBoxContainer) -> void:
	var income_card := PanelContainer.new()
	income_card.name = "IncomeCard"
	income_card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_CREAM_SOFT, StorybookUI.COL_WOOD, 2, 20, 18.0, 14.0, 2)
	)
	parent.add_child(income_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	income_card.add_child(vbox)

	# 标题与综合倍率芯片
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	vbox.add_child(top_row)

	var section_title := Label.new()
	section_title.text = "收益与建筑功效"
	section_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	section_title.add_theme_color_override("font_color", StorybookUI.COL_INK)
	section_title.add_theme_font_size_override("font_size", 26)
	top_row.add_child(section_title)

	_total_mult_pill = PanelContainer.new()
	_total_mult_pill.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#FFF1D2"), StorybookUI.COL_GOLD_DARK, 2, 12, 12.0, 4.0, 0)
	)
	top_row.add_child(_total_mult_pill)

	_total_mult_label = Label.new()
	_total_mult_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_total_mult_label.add_theme_font_size_override("font_size", 22)
	_total_mult_pill.add_child(_total_mult_label)

	# 核心实收（视觉最高优先级）
	_effective_income_label = Label.new()
	_effective_income_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_effective_income_label.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK)
	_effective_income_label.add_theme_font_size_override("font_size", 27)
	vbox.add_child(_effective_income_label)

	# 基础产出芯片流
	_base_income_hbox = HFlowContainer.new()
	_base_income_hbox.add_theme_constant_override("h_separation", 10)
	_base_income_hbox.add_theme_constant_override("v_separation", 6)
	vbox.add_child(_base_income_hbox)

	# 功能/被动作用说明（被动店、产区、民宅、装饰显示真实作用）
	_effect_desc_label = Label.new()
	_effect_desc_label.visible = false
	_effect_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_effect_desc_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_effect_desc_label.add_theme_font_size_override("font_size", 22)
	vbox.add_child(_effect_desc_label)

	# 折叠/展开倍率与商圈明细按钮（P2-10）
	_details_toggle_btn = Button.new()
	_details_toggle_btn.name = "MultiplierDetailsToggle"
	_details_toggle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details_toggle_btn.custom_minimum_size = Vector2(0.0, 68.0)
	_details_toggle_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_details_toggle_btn.add_theme_font_size_override("font_size", 22)
	StorybookUI.style_cta_button(_details_toggle_btn, "cream", 12)
	_details_toggle_btn.pressed.connect(_on_toggle_details_pressed)
	vbox.add_child(_details_toggle_btn)

	# 可折叠明细区
	_details_vbox = VBoxContainer.new()
	_details_vbox.name = "DetailsVBox"
	_details_vbox.visible = _details_expanded
	_details_vbox.add_theme_constant_override("separation", 8)
	vbox.add_child(_details_vbox)

	_level_bonus_label = Label.new()
	_level_bonus_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_level_bonus_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_level_bonus_label.add_theme_font_size_override("font_size", 22)
	_details_vbox.add_child(_level_bonus_label)

	_staff_bonus_label = Label.new()
	_staff_bonus_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_staff_bonus_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_staff_bonus_label.add_theme_font_size_override("font_size", 22)
	_details_vbox.add_child(_staff_bonus_label)

	_fever_detail_label = Label.new()
	_fever_detail_label.visible = false
	_fever_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fever_detail_label.add_theme_color_override("font_color", StorybookUI.COL_CORAL_DARK)
	_fever_detail_label.add_theme_font_size_override("font_size", 22)
	_details_vbox.add_child(_fever_detail_label)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(0.0, 2.0)
	divider.color = Color("#E4D1B4")
	_details_vbox.add_child(divider)

	_synergy_header_label = Label.new()
	_synergy_header_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_synergy_header_label.add_theme_font_size_override("font_size", 24)
	_details_vbox.add_child(_synergy_header_label)

	_synergy_list_vbox = VBoxContainer.new()
	_synergy_list_vbox.name = "SynergyList"
	_synergy_list_vbox.add_theme_constant_override("separation", 8)
	_details_vbox.add_child(_synergy_list_vbox)


func _build_staff_section(parent: VBoxContainer) -> void:
	_staff_row_panel = PanelContainer.new()
	_staff_row_panel.name = "StaffRow"
	_staff_row_panel.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#FFFDF8"), StorybookUI.COL_WOOD_LIGHT, 2, 20, 14.0, 12.0, 2)
	)
	parent.add_child(_staff_row_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	_staff_row_panel.add_child(hbox)

	var avatar_box := PanelContainer.new()
	avatar_box.custom_minimum_size = Vector2(76.0, 76.0)
	avatar_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	avatar_box.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_CREAM_SOFT, StorybookUI.COL_WOOD_LIGHT, 2, 16, 5.0, 5.0, 0)
	)
	hbox.add_child(avatar_box)

	_staff_avatar_rect = TextureRect.new()
	_staff_avatar_rect.custom_minimum_size = Vector2(62.0, 62.0)
	_staff_avatar_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_staff_avatar_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	avatar_box.add_child(_staff_avatar_rect)

	var info_vbox := VBoxContainer.new()
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info_vbox.add_theme_constant_override("separation", 4)
	hbox.add_child(info_vbox)

	_staff_name_label = Label.new()
	_staff_name_label.name = "StaffNameLabel"
	_staff_name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_staff_name_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_staff_name_label.add_theme_font_size_override("font_size", 25)
	info_vbox.add_child(_staff_name_label)

	_staff_desc_label = Label.new()
	_staff_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_staff_desc_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_staff_desc_label.add_theme_font_size_override("font_size", 22)
	info_vbox.add_child(_staff_desc_label)

	_switch_staff_btn = Button.new()
	_switch_staff_btn.name = "SwitchStaffButton"
	_switch_staff_btn.text = "切换店员"
	_switch_staff_btn.custom_minimum_size = Vector2(158.0, 74.0)
	_switch_staff_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_switch_staff_btn.add_theme_font_size_override("font_size", 24)
	StorybookUI.style_cta_button(_switch_staff_btn, "wood", 16)
	_switch_staff_btn.pressed.connect(_on_switch_staff_pressed)
	hbox.add_child(_switch_staff_btn)


func _build_action_section(parent: VBoxContainer) -> void:
	var action_vbox := VBoxContainer.new()
	action_vbox.name = "ActionRow"
	action_vbox.add_theme_constant_override("separation", 10)
	parent.add_child(action_vbox)

	var top_action_hbox := HBoxContainer.new()
	top_action_hbox.add_theme_constant_override("separation", 10)
	action_vbox.add_child(top_action_hbox)

	_upgrade_btn = Button.new()
	_upgrade_btn.name = "UpgradeButton"
	_upgrade_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_upgrade_btn.custom_minimum_size = Vector2(0.0, 80.0)
	_upgrade_btn.add_theme_font_size_override("font_size", 25)
	_upgrade_btn.icon = StorybookUI.load_icon(ICON_COIN_FISH, 30)
	StorybookUI.style_cta_button(_upgrade_btn, "gold", 16)
	_upgrade_btn.pressed.connect(_on_upgrade_pressed)
	top_action_hbox.add_child(_upgrade_btn)

	_recipe_btn = Button.new()
	_recipe_btn.name = "RecipeBookButton"
	_recipe_btn.visible = false
	_recipe_btn.custom_minimum_size = Vector2(196.0, 80.0)
	_recipe_btn.add_theme_font_size_override("font_size", 24)
	_recipe_btn.text = "菜谱研发"
	StorybookUI.style_cta_button(_recipe_btn, "mint", 16)
	_recipe_btn.pressed.connect(_on_recipe_btn_pressed)
	top_action_hbox.add_child(_recipe_btn)

	_primary_cta_btn = Button.new()
	_primary_cta_btn.name = "PrimaryCtaButton"
	_primary_cta_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_primary_cta_btn.custom_minimum_size = Vector2(0.0, 88.0)
	_primary_cta_btn.add_theme_font_size_override("font_size", 28)
	_primary_cta_btn.pressed.connect(_on_primary_cta_pressed)
	action_vbox.add_child(_primary_cta_btn)

	_cozy_note_panel = PanelContainer.new()
	_cozy_note_panel.name = "CozyNotePanel"
	_cozy_note_panel.visible = false
	_cozy_note_panel.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#E3F4E8"), StorybookUI.COL_MINT_DARK, 2, 16, 16.0, 12.0, 2)
	)
	action_vbox.add_child(_cozy_note_panel)

	_cozy_note_label = Label.new()
	_cozy_note_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cozy_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cozy_note_label.add_theme_color_override("font_color", Color("#1F5A37"))
	_cozy_note_label.add_theme_font_size_override("font_size", 22)
	_cozy_note_panel.add_child(_cozy_note_label)


func _refresh_view() -> void:
	if not _built:
		return
	var b_data: BuildingData = _get_building_data()
	if b_data == null:
		return

	var bid: String = b_data.building_id
	var iid: String = _get_instance_id(bid)
	var origin_cell: Vector2i = _get_origin_cell()
	var current_lv: int = _get_current_level(iid)
	var is_upgradeable: bool = _is_building_upgradeable(b_data, iid)
	var branch_suffix: String = _get_branch_suffix(bid, iid)

	# 1. Header
	_thumb_rect.texture = _load_building_thumbnail(bid)
	if is_upgradeable:
		_title_label.text = "%s%s  Lv.%d" % [b_data.display_name, branch_suffix, current_lv]
	else:
		_title_label.text = "%s%s" % [b_data.display_name, branch_suffix]
	_apply_category_badge(b_data.category)

	var fever_sec: float = _get_fever_remaining(iid)
	var is_fever: bool = fever_sec > 0.0 or _get_node_is_fever()
	_fever_header_pill.visible = is_fever
	if is_fever:
		_fever_header_label.text = "🔥 热潮 ×2 (%ds)" % int(ceil(fever_sec)) if fever_sec > 0.0 else "🔥 热潮 ×2"

	# 2. Supply / Shortage priority banner
	var is_shortage: bool = _refresh_supply_banner(b_data, bid, iid)

	# 3. Income & multipliers
	var level_mult: float = 1.0 + float(maxi(0, current_lv - 1)) * LEVEL_BONUS_STEP if is_upgradeable else 1.0
	var level_pct: int = int(round((level_mult - 1.0) * 100.0))
	var supports_staff: bool = b_data.category == "shop" or b_data.category == "producer"
	var staff_mult: float = (
		ResidentManager.get_shop_talent_multiplier(iid)
		if (supports_staff and is_instance_valid(ResidentManager))
		else 1.0
	)
	var staff_pct: int = int(round((staff_mult - 1.0) * 100.0))
	var active_synergies: Array[Dictionary] = SynergyManager.get_synergies_for(bid, origin_cell) if is_instance_valid(SynergyManager) else []
	var synergy_mult: float = SynergyManager.get_multiplier_for(bid, origin_cell) if is_instance_valid(SynergyManager) else 1.0
	var synergy_pct: int = int(round((synergy_mult - 1.0) * 100.0))
	var recipe_mult: float = RecipeManager.get_shop_recipe_multiplier(bid) if is_instance_valid(RecipeManager) else 1.0
	var recipe_pct: int = int(round((recipe_mult - 1.0) * 100.0))
	var has_recipes: bool = RecipeCatalog.get_shop_ids().has(bid)
	var rep_stars: int = RecipeManager.get_shop_reputation_stars(bid) if (is_instance_valid(RecipeManager) and has_recipes) else 0
	var fever_mult: float = 2.0 if is_fever else 1.0
	var combined_mult: float = level_mult * staff_mult * synergy_mult * recipe_mult * fever_mult
	var shortage_mult: float = GameManager.SHORTAGE_REVENUE_MULT if (is_shortage and is_instance_valid(GameManager)) else 1.0

	if b_data.category == "housing":
		_total_mult_label.text = "舒适床位 +4"
	elif b_data.coins_per_minute <= 0.0 and b_data.fish_per_minute <= 0.0 and b_data.category == "producer":
		_total_mult_label.text = "产区效率 ×%.2f" % combined_mult
	else:
		_total_mult_label.text = "综合倍率 ×%.2f" % (combined_mult * shortage_mult)

	_rebuild_base_income_row(b_data, combined_mult * shortage_mult, is_shortage, current_lv)

	var detail_arrow: String = "▴ 收起倍率与商圈明细" if _details_expanded else "▾ 展开倍率与商圈明细"
	var syn_tag: String = "商圈已激活 %d 项 (+%d%%)" % [active_synergies.size(), synergy_pct] if not active_synergies.is_empty() else "可查商圈组合"
	_details_toggle_btn.text = "%s（%s）" % [detail_arrow, syn_tag]
	_details_vbox.visible = _details_expanded

	if is_upgradeable:
		if has_recipes and rep_stars > 0:
			_level_bonus_label.text = "• 等级 Lv.%d（+%d%%） · 菜谱口碑 %d★（+%d%%）" % [current_lv, level_pct, rep_stars, recipe_pct]
		else:
			_level_bonus_label.text = "• 等级加成：Lv.%d（+%d%%）" % [current_lv, level_pct]
	else:
		_level_bonus_label.text = "• 建筑等级：固定功效（不随等级变化）"

	var assigned: SpeciesData = ResidentManager.get_assigned_species(iid) if (supports_staff and is_instance_valid(ResidentManager)) else null
	if not supports_staff:
		_staff_bonus_label.text = "• 驻店员工：该类建筑无需派驻员工"
		_staff_bonus_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	elif assigned != null:
		var match_tag: String = "★ 专长匹配" if assigned.talent_shop_id == bid else "通用协助"
		_staff_bonus_label.text = "• 店员天赋：%s（%s，+%d%%）" % [assigned.display_name, match_tag, staff_pct]
		_staff_bonus_label.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK if assigned.talent_shop_id == bid else StorybookUI.COL_INK)
	else:
		_staff_bonus_label.text = "• 店员天赋：暂无驻店员工（+0%）"
		_staff_bonus_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)

	_fever_detail_label.visible = is_fever
	if is_fever:
		if fever_sec > 0.0:
			_fever_detail_label.text = "🔥 营业热潮生效中：产出 ×2（剩余 %d 秒）" % int(ceil(fever_sec))
		else:
			_fever_detail_label.text = "🔥 营业热潮生效中：产出 ×2"

	_synergy_header_label.text = "商圈组合加成（+%d%%）" % synergy_pct if synergy_pct > 0 else "商圈组合加成（未激活）"
	_rebuild_synergy_badges(b_data, origin_cell, active_synergies)

	# 4. Staff row (only for shop & producer)
	_staff_row_panel.visible = supports_staff
	if supports_staff:
		_refresh_staff_row(bid, iid, assigned, staff_pct)

	# 5. Action row
	_refresh_action_row(b_data, bid, iid, current_lv, is_upgradeable)


func _refresh_supply_banner(b_data: BuildingData, bid: String, iid: String) -> bool:
	_quick_restock_iid = ""
	_quick_restock_btn.visible = false
	if not is_instance_valid(InventoryManager):
		_supply_panel.visible = false
		return false

	var req_item: String = InventoryManager.get_shop_required_item(bid)
	if req_item.is_empty():
		_supply_panel.visible = false
		return false

	_supply_panel.visible = true
	var item_meta: Dictionary = InventoryManager.get_item_meta(req_item)
	var item_name: String = InventoryManager.get_item_display_name(req_item)
	var source_bid: String = str(item_meta.get("source_building_id", ""))
	var source_name: String = str(item_meta.get("source_name", "上游产区"))
	var stock_cnt: int = InventoryManager.get_count(req_item)
	var stock_cap: int = InventoryManager.capacity

	var shortage_txt: String = ""
	if is_instance_valid(GameManager):
		shortage_txt = GameManager.get_building_shortage_text(iid)
		if shortage_txt.is_empty() and iid != bid:
			shortage_txt = GameManager.get_building_shortage_text(bid)

	var is_short: bool = (not shortage_txt.is_empty()) or stock_cnt <= 0
	var is_low: bool = (not is_short) and stock_cnt <= 2

	if is_short:
		_supply_panel.add_theme_stylebox_override(
			"panel",
			StorybookUI.make_panel_box(Color("#FDEAE6"), StorybookUI.COL_DANGER_DARK, 2, 16, 14.0, 10.0, 1)
		)
		_supply_label.add_theme_color_override("font_color", StorybookUI.COL_DANGER_DARK)
		_supply_label.text = "⚠ 缺料降速（收益 35%%）：缺少【%s】· 请前往「%s」补货" % [item_name, source_name]
		_setup_quick_restock_button(source_bid)
	elif is_low:
		_supply_panel.add_theme_stylebox_override(
			"panel",
			StorybookUI.make_panel_box(Color("#FFF2D6"), StorybookUI.COL_GOLD_DARK, 2, 16, 14.0, 10.0, 1)
		)
		_supply_label.add_theme_color_override("font_color", Color("#7A4A0A"))
		_supply_label.text = "原料偏少：%s 仅剩 %d/%d（产区：%s）" % [item_name, stock_cnt, stock_cap, source_name]
		_setup_quick_restock_button(source_bid)
	else:
		_supply_panel.add_theme_stylebox_override(
			"panel",
			StorybookUI.make_panel_box(Color("#EAF6EE"), StorybookUI.COL_MINT_DARK, 2, 16, 14.0, 9.0, 0)
		)
		_supply_label.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK)
		_supply_label.text = "✓ 供货充足：%s %d/%d · 当前 100%% 满额营业" % [item_name, stock_cnt, stock_cap]

	return is_short


func _setup_quick_restock_button(source_bid: String) -> void:
	if source_bid != "producer_garden" and source_bid != "producer_supply_dock":
		return
	if not is_instance_valid(GameManager):
		return
	var best_iid: String = ""
	var min_cd: float = INF
	for entry in GameManager.placed_buildings:
		if str(entry.get("building_id", "")) != source_bid:
			continue
		var candidate_iid: String = str(entry.get("instance_id", ""))
		if candidate_iid.is_empty():
			candidate_iid = source_bid
		var cd: float = GameManager.get_harvest_cooldown(candidate_iid)
		if cd <= 0.0:
			best_iid = candidate_iid
			min_cd = 0.0
			break
		if cd < min_cd:
			min_cd = cd
			best_iid = candidate_iid

	if best_iid.is_empty():
		return
	_quick_restock_iid = best_iid
	_quick_restock_btn.visible = true
	if min_cd <= 0.0:
		_quick_restock_btn.disabled = false
		_quick_restock_btn.text = "快捷手收补货"
		StorybookUI.style_cta_button(_quick_restock_btn, "mint", 12)
	else:
		_quick_restock_btn.disabled = true
		_quick_restock_btn.text = "%ds 后可收" % int(ceil(min_cd))
		StorybookUI.style_cta_button(_quick_restock_btn, "cream", 12)


func _rebuild_base_income_row(b_data: BuildingData, effective_mult: float, is_shortage: bool, current_lv: int) -> void:
	for child in _base_income_hbox.get_children():
		child.queue_free()

	var bid: String = b_data.building_id
	var eff_parts: Array[String] = []
	if b_data.coins_per_minute > 0.0:
		_add_income_chip(_base_income_hbox, ICON_COIN_FISH, "基础 %.0f 小鱼干/分" % b_data.coins_per_minute)
		eff_parts.append("%.1f 小鱼干/分" % (b_data.coins_per_minute * effective_mult))
	if b_data.fish_per_minute > 0.0:
		_add_income_chip(_base_income_hbox, ICON_FRESH_FISH, "基础 %.1f 鲜鱼/分" % b_data.fish_per_minute)
		eff_parts.append("%.1f 鲜鱼/分" % (b_data.fish_per_minute * effective_mult))

	if not eff_parts.is_empty():
		var suffix: String = "（缺料降速中）" if is_shortage else ""
		_effective_income_label.text = "当前约 %s%s" % [" · ".join(eff_parts), suffix]
		_effective_income_label.add_theme_color_override("font_color", StorybookUI.COL_DANGER_DARK if is_shortage else StorybookUI.COL_MINT_DARK)
	elif bid == "producer_garden":
		var p_qty: int = 4 + maxi(0, current_lv - 1)
		var c_qty: int = 2 + maxi(0, current_lv - 1)
		_effective_income_label.text = "自动生长：蒸南瓜 / 新鲜猫薄荷"
		_effective_income_label.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK)
		_add_text_chip(_base_income_hbox, "手收：南瓜 +%d · 猫薄荷 +%d（15s冷却）" % [p_qty, c_qty])
	elif bid == "producer_supply_dock":
		var dog_open: bool = is_instance_valid(GameManager) and GameManager.unlocked_districts.has("dog_park")
		var bone_txt: String = " / 秘制大骨头" if dog_open else ""
		_effective_income_label.text = "自动补货：鸡胸肉 / 蛋黄 / 鸭肉%s" % bone_txt
		_effective_income_label.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK)
		var base_up: int = maxi(0, current_lv - 1)
		_add_text_chip(_base_income_hbox, "卸货：鸡+%d 蛋+%d 鸭+%d%s" % [5 + base_up, 4 + base_up, 3 + base_up, (" 骨+%d" % (3 + base_up)) if dog_open else ""])
	elif bid == "housing_cat_house":
		var placed: Array = GameManager.placed_buildings if is_instance_valid(GameManager) else []
		var res_cnt: int = ResidentManager.get_resident_count() if is_instance_valid(ResidentManager) else 0
		var bed_cap: int = ResidentManager.get_housing_capacity(placed) if is_instance_valid(ResidentManager) else 6
		var is_comfy: bool = res_cnt <= bed_cap
		_effective_income_label.text = "全镇舒适床位：%d / %d（每栋 +4 床位）" % [res_cnt, bed_cap]
		_effective_income_label.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK if is_comfy else StorybookUI.COL_DANGER_DARK)
		_add_text_chip(_base_income_hbox, "✓ 床位充足：休息回体 ×2" if is_comfy else "⚠ 已超床位：暂不提供休息加速")
	else:
		_effective_income_label.text = "小镇特色功能与街景建筑"
		_effective_income_label.add_theme_color_override("font_color", StorybookUI.COL_INK)

	# 针对被动商店、码头、菜园、补给站、民宅、猫爬架给出真实作用说明
	var effect_text: String = _get_real_effect_summary(b_data, current_lv)
	_effect_desc_label.visible = not effect_text.is_empty()
	_effect_desc_label.text = effect_text


func _get_real_effect_summary(b_data: BuildingData, current_lv: int) -> String:
	var syn_range: int = SynergyManager.SYNERGY_RANGE if is_instance_valid(SynergyManager) else 5
	match b_data.building_id:
		"shop_massage":
			return "真实功效：自动营业赚取小鱼干，并让全城休息中的居民体力恢复效率额外 +50%（仅对休息中生效）。"
		"shop_catnip_cafe":
			return "真实功效：高客单价自动营业店铺，消耗仓库「新鲜猫薄荷」维持 100% 满额收益；派驻店员与升级收益更高。"
		"producer_pier":
			if current_lv >= 2:
				return "真实功效：Lv.%d 自动产出鲜小鱼与肥美三文鱼；也可进店手钓获取大量鲜鱼与三文鱼。" % current_lv
			return "真实功效：自动产出鲜小鱼；升级至 Lv.2 后可自动产出「肥美三文鱼」，也可随时进店手钓。"
		"producer_garden":
			return "真实功效：持续自动产出蒸南瓜与猫薄荷，升级可提升自动产量与每次手收数量。"
		"producer_supply_dock":
			return "真实功效：持续自动补给鸡胸肉、蛋黄与鸭肉（开通汪汪公园后增供秘制大骨头），升级提升卸货量。"
		"housing_cat_house":
			return "真实功效：提供 +4 居民舒适床位；居民数不超过床位上限时，休息中的居民体力恢复翻倍，并可为周边 %d 格洗护屋激活【治愈转角 +20%%】。" % syn_range
		"decor_cat_tree":
			return "真实功效：提供少量小鱼干收益，为周边 %d 格店铺激活【人气商圈 +12%%】（洗护屋额外【治愈转角 +20%%】），床位充足时亦可提供休息回体加成。" % syn_range
		_:
			return b_data.description


func _add_income_chip(parent: Control, icon_path: String, text_val: String) -> void:
	var wrap := HBoxContainer.new()
	wrap.add_theme_constant_override("separation", 6)
	var tex: Texture2D = StorybookUI.load_icon(icon_path, 28)
	if tex != null:
		var icon_rect := TextureRect.new()
		icon_rect.texture = tex
		icon_rect.custom_minimum_size = Vector2(28.0, 28.0)
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		wrap.add_child(icon_rect)
	var lbl := Label.new()
	lbl.text = text_val
	lbl.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	lbl.add_theme_font_size_override("font_size", 22)
	wrap.add_child(lbl)
	parent.add_child(wrap)


func _add_text_chip(parent: Control, text_val: String) -> void:
	var lbl := Label.new()
	lbl.text = text_val
	# 注意：HFlowContainer 内禁止设置 autowrap，避免被压成每行单字竖排
	lbl.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	lbl.add_theme_font_size_override("font_size", 22)
	parent.add_child(lbl)


func _rebuild_synergy_badges(b_data: BuildingData, origin_cell: Vector2i, active_synergies: Array[Dictionary]) -> void:
	for child in _synergy_list_vbox.get_children():
		child.queue_free()

	var bid: String = b_data.building_id
	for combo in active_synergies:
		var pill := PanelContainer.new()
		pill.add_theme_stylebox_override(
			"panel",
			StorybookUI.make_panel_box(Color("#DFF3E6"), StorybookUI.COL_MINT_DARK, 2, 14, 14.0, 8.0, 0)
		)
		var pill_vbox := VBoxContainer.new()
		pill_vbox.add_theme_constant_override("separation", 2)
		pill.add_child(pill_vbox)

		var bonus_pct: int = int(round(float(combo.get("bonus", 0.0)) * 100.0))
		var name_lbl := Label.new()
		name_lbl.text = "✓ 【%s】 +%d%%" % [str(combo.get("name", "")), bonus_pct]
		name_lbl.add_theme_color_override("font_color", Color("#1F5A37"))
		name_lbl.add_theme_font_size_override("font_size", 23)
		pill_vbox.add_child(name_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = str(combo.get("desc", ""))
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_color_override("font_color", Color("#2F6245"))
		desc_lbl.add_theme_font_size_override("font_size", 22)
		pill_vbox.add_child(desc_lbl)

		_synergy_list_vbox.add_child(pill)

	# 提示 1 条附近可解锁的商圈组合
	var potentials: Array[Dictionary] = SynergyManager.get_potential_synergies_for(bid, origin_cell) if is_instance_valid(SynergyManager) else []
	if not potentials.is_empty():
		var first_pot: Dictionary = potentials[0]
		_add_muted_synergy_hint("💡 可解锁组合：%s" % str(first_pot.get("hint", "")))
	elif active_synergies.is_empty():
		var helper_hint: String = _get_provider_synergy_hint(b_data)
		_add_muted_synergy_hint(helper_hint)


func _add_muted_synergy_hint(hint_text: String) -> void:
	var hint_pill := PanelContainer.new()
	hint_pill.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#F3E8D4"), StorybookUI.COL_WOOD_LIGHT, 2, 14, 14.0, 8.0, 0)
	)
	var hint_lbl := Label.new()
	hint_lbl.text = hint_text
	hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	hint_lbl.add_theme_font_size_override("font_size", 22)
	hint_pill.add_child(hint_lbl)
	_synergy_list_vbox.add_child(hint_pill)


func _get_provider_synergy_hint(b_data: BuildingData) -> String:
	var syn_range: int = SynergyManager.SYNERGY_RANGE if is_instance_valid(SynergyManager) else 5
	match b_data.building_id:
		"producer_pier":
			return "💡 周边 %d 格内的猫饭馆 / 烤鱼摊可获得【鲜味直达 +15%%】加成" % syn_range
		"producer_garden":
			return "💡 周边 %d 格内的鲜食猫饭馆可获得【田园现采 +15%%】加成" % syn_range
		"decor_cat_tree":
			return "💡 为周边 %d 格店铺提供【人气商圈 +12%%】加成，洗护屋额外触发【治愈转角 +20%%】" % syn_range
		"housing_cat_house":
			return "💡 周边 %d 格内的蓬松洗护屋可获得【治愈转角 +20%%】加成" % syn_range
		_:
			return "💡 调整建筑排布，靠近喷泉、地标或互补店铺 %d 格内可点亮商圈组合加成" % syn_range


func _refresh_staff_row(bid: String, iid: String, assigned: SpeciesData, staff_pct: int) -> void:
	if assigned != null:
		var sp_tex: Texture2D = _load_species_avatar(assigned.species_id)
		_staff_avatar_rect.texture = sp_tex if sp_tex != null else StorybookUI.load_icon(ICON_CAT_PAW, 56)
		_staff_avatar_rect.modulate = Color.WHITE
		var inst: ResidentInstance = ResidentManager.get_assigned_instance(iid) if is_instance_valid(ResidentManager) else null
		if inst != null:
			var trait_nm: String = ResidentManager.get_trait_name(inst.trait_id)
			var tired_tag: String = " 💤困啦" if inst.is_tired() else ""
			_staff_name_label.text = "%s（%s Lv.%d）%s" % [inst.nickname, assigned.display_name, inst.level, tired_tag]
			_staff_desc_label.text = "• 体力 %d%% · 心情 %d%% · %s（+%d%%）" % [int(round(inst.stamina)), int(round(inst.mood)), trait_nm, staff_pct]
			_staff_desc_label.add_theme_color_override("font_color", StorybookUI.COL_CORAL_DARK if inst.is_tired() else (StorybookUI.COL_MINT_DARK if assigned.talent_shop_id == bid else StorybookUI.COL_INK_SOFT))
		else:
			_staff_name_label.text = "驻店员工：%s" % assigned.display_name
			if assigned.talent_shop_id == bid:
				_staff_desc_label.text = "★ 天赋专长匹配！当前产出 +%d%%" % staff_pct
				_staff_desc_label.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK)
			else:
				_staff_desc_label.text = "• 通用协助中（产出 +%d%%），换专长猫咪加成更高哦~" % staff_pct
				_staff_desc_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	else:
		_staff_avatar_rect.texture = StorybookUI.load_icon(ICON_CAT_PAW, 56)
		_staff_avatar_rect.modulate = Color(0.55, 0.45, 0.36, 0.72)
		_staff_name_label.text = "暂无驻店员工"
		_staff_desc_label.text = "点击右侧「切换店员」派驻小猫，挂机与离线收益都会提升~"
		_staff_desc_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)


func _refresh_action_row(b_data: BuildingData, bid: String, iid: String, current_lv: int, is_upgradeable: bool) -> void:
	if not is_upgradeable:
		_upgrade_btn.disabled = true
		_upgrade_btn.icon = null
		_upgrade_btn.text = "固定功效（无需升级）"
		StorybookUI.style_badge_button(_upgrade_btn, Color("#EFE3CE"), StorybookUI.COL_WOOD, StorybookUI.COL_INK_SOFT, 16)
	else:
		_upgrade_btn.icon = StorybookUI.load_icon(ICON_COIN_FISH, 28)
		var upgrade_cost: int = GameManager.get_upgrade_cost(iid) if is_instance_valid(GameManager) else -1
		if upgrade_cost >= 0:
			_upgrade_btn.disabled = false
			_upgrade_btn.text = "升级 Lv.%d (%d)" % [current_lv + 1, upgrade_cost]
			StorybookUI.style_cta_button(_upgrade_btn, "gold", 16)
		else:
			_upgrade_btn.disabled = true
			_upgrade_btn.text = "已满级 Lv.%d" % current_lv
			StorybookUI.style_badge_button(_upgrade_btn, Color("#DCF2E4"), StorybookUI.COL_MINT_DARK, StorybookUI.COL_MINT_DARK, 16)

	var has_recipes: bool = RecipeCatalog.get_shop_ids().has(bid)
	_recipe_btn.visible = has_recipes
	if has_recipes and is_instance_valid(RecipeManager):
		var unlocked_cnt: int = RecipeManager.get_unlocked_count(bid)
		var total_cnt: int = RecipeCatalog.get_recipes_for_shop(bid).size()
		_recipe_btn.text = "菜谱 (%d/%d)" % [unlocked_cnt, total_cnt]

	var syn_range: int = SynergyManager.SYNERGY_RANGE if is_instance_valid(SynergyManager) else 5

	if b_data.minigame_scene_path != "":
		_primary_cta_btn.visible = true
		_primary_cta_btn.disabled = false
		_cozy_note_panel.visible = false
		_primary_cta_btn.text = "亲自下海钓鱼！" if bid == "producer_pier" else "亲自进店营业！"
		_primary_cta_btn.icon = StorybookUI.load_icon(ICON_FRESH_FISH if bid == "producer_pier" else ICON_BELL_SERVE, 34)
		StorybookUI.style_cta_button(_primary_cta_btn, "mint" if bid == "producer_pier" else "coral", 18)
	elif b_data.category == "producer":
		_primary_cta_btn.visible = true
		_cozy_note_panel.visible = false
		var cd: float = GameManager.get_harvest_cooldown(iid) if is_instance_valid(GameManager) else 0.0
		if cd > 0.0:
			_primary_cta_btn.disabled = true
			_primary_cta_btn.text = "原料准备中（%d 秒后可收）" % int(ceil(cd))
			_primary_cta_btn.icon = null
			StorybookUI.style_cta_button(_primary_cta_btn, "cream", 18)
		else:
			_primary_cta_btn.disabled = false
			_primary_cta_btn.text = "收取产区物资"
			_primary_cta_btn.icon = StorybookUI.load_icon(ICON_FRESH_FISH, 32)
			StorybookUI.style_cta_button(_primary_cta_btn, "mint", 18)
	elif b_data.category == "shop":
		_primary_cta_btn.visible = false
		_cozy_note_panel.visible = true
		if bid == "shop_massage":
			_cozy_note_label.text = "全自动理疗商铺 · 持续赚取小鱼干，并令全城休息中的小猫回体效率 +50%！"
		elif bid == "shop_catnip_cafe":
			_cozy_note_label.text = "全自动高客单商铺 · 消耗「新鲜猫薄荷」自动高额营业，派驻员工收益更高！"
		else:
			_cozy_note_label.text = b_data.description if not b_data.description.is_empty() else "全自动营业商铺 · 派驻员工与升级可持续提升收益！"
	elif bid == "housing_cat_house":
		_primary_cta_btn.visible = false
		_cozy_note_panel.visible = true
		_cozy_note_label.text = "提供 +4 居民舒适床位 · 床位充足时休息回体翻倍（超床位不提供休息加速）"
	else:
		_primary_cta_btn.visible = false
		_cozy_note_panel.visible = true
		_cozy_note_label.text = "为周边 %d 格店铺提供【人气商圈 +12%%】加成，洗护屋额外【治愈转角 +20%%】！" % syn_range


func _apply_category_badge(category: String) -> void:
	var badge_text: String = "小镇建筑"
	var bg_col: Color = StorybookUI.COL_CREAM_DARK
	var border_col: Color = StorybookUI.COL_WOOD
	match category:
		"shop":
			badge_text = "经营店铺"
			bg_col = Color("#FFE6D8")
			border_col = StorybookUI.COL_CORAL_DARK
		"producer":
			badge_text = "上游产区"
			bg_col = Color("#DCF2EB")
			border_col = StorybookUI.COL_MINT_DARK
		"decor":
			badge_text = "街景装潢"
			bg_col = Color("#FCEFD0")
			border_col = StorybookUI.COL_GOLD_DARK
		"housing":
			badge_text = "居民住宅"
			bg_col = Color("#F3E4CE")
			border_col = StorybookUI.COL_WOOD
	_category_label.text = badge_text
	_category_pill.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(bg_col, border_col, 2, 12, 10.0, 3.0, 0)
	)


func _on_toggle_details_pressed() -> void:
	if is_instance_valid(AudioManager):
		AudioManager.play_sfx("ui_click")
	_details_expanded = not _details_expanded
	_refresh_view()


func _on_quick_restock_pressed() -> void:
	if _quick_restock_iid.is_empty() or not is_instance_valid(GameManager):
		return
	var res: Dictionary = GameManager.harvest_producer(_quick_restock_iid)
	var msg: String = str(res.get("message", ""))
	if bool(res.get("ok", false)):
		if is_instance_valid(AudioManager):
			AudioManager.play_sfx("coin_earn", -2.0, 0.05)
	else:
		if is_instance_valid(AudioManager):
			AudioManager.play_sfx("ui_click")
	if not msg.is_empty():
		GameManager.show_toast(msg)
	_refresh_view()


func _on_upgrade_pressed() -> void:
	var b_data: BuildingData = _get_building_data()
	if b_data == null or not is_instance_valid(GameManager):
		return
	var bid: String = b_data.building_id
	var iid: String = _get_instance_id(bid)
	if not _is_building_upgradeable(b_data, iid):
		return
	var cost: int = GameManager.get_upgrade_cost(iid)
	if cost < 0:
		return
	if GameManager.upgrade_shop(iid):
		if is_instance_valid(AudioManager):
			AudioManager.play_sfx("build_place", -1.0, 0.04)
		var new_lv: int = GameManager.get_shop_level(iid)
		GameManager.show_toast("「%s%s」成功升级至 Lv.%d！" % [b_data.display_name, _get_branch_suffix(bid, iid), new_lv])
		_refresh_view()
	else:
		if is_instance_valid(AudioManager):
			AudioManager.play_sfx("cat_grumpy", -3.0, 0.05)
		GameManager.show_toast("小鱼干不足（升级需要 %d 小鱼干）！" % cost)


func _on_primary_cta_pressed() -> void:
	var b_data: BuildingData = _get_building_data()
	if b_data == null:
		return
	if is_instance_valid(AudioManager):
		AudioManager.play_sfx("ui_click")
	if b_data.minigame_scene_path != "":
		enter_minigame_requested.emit(_building_node)
		_close_popup(false)
	elif b_data.category == "producer":
		harvest_requested.emit(_building_node)
		_close_popup(false)


func _on_switch_staff_pressed() -> void:
	if is_instance_valid(AudioManager):
		AudioManager.play_sfx("ui_click")
	open_roster_requested.emit()


func _on_recipe_btn_pressed() -> void:
	var b_data: BuildingData = _get_building_data()
	if b_data == null:
		return
	if is_instance_valid(AudioManager):
		AudioManager.play_sfx("ui_click")
	open_recipe_book_requested.emit(b_data.building_id)


func _on_backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			_close_popup(true)
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			accept_event()
			_close_popup(true)


func _close_popup(play_sfx: bool = true) -> void:
	if _closing:
		return
	_closing = true
	if play_sfx and is_instance_valid(AudioManager):
		AudioManager.play_sfx("ui_click")
	closed.emit()
	queue_free()


func _is_building_upgradeable(b_data: BuildingData, iid: String) -> bool:
	if b_data == null:
		return false
	if b_data.category == "housing" or b_data.category == "decor":
		if is_instance_valid(GameManager) and GameManager.has_method("is_building_upgradeable"):
			return bool(GameManager.call("is_building_upgradeable", iid))
		return false
	return true


func _get_building_data() -> BuildingData:
	if _building_node == null or not is_instance_valid(_building_node):
		return null
	var raw: Variant = _building_node.get("data")
	if raw is BuildingData:
		return raw as BuildingData
	return null


func _get_origin_cell() -> Vector2i:
	if _building_node == null or not is_instance_valid(_building_node):
		return Vector2i.ZERO
	var raw: Variant = _building_node.get("grid_origin")
	if raw is Vector2i:
		return raw as Vector2i
	return Vector2i.ZERO


func _get_instance_id(fallback_bid: String = "") -> String:
	if _building_node != null and is_instance_valid(_building_node):
		var raw_iid: Variant = _building_node.get("instance_id")
		if raw_iid != null and not str(raw_iid).is_empty():
			return str(raw_iid)
	var origin: Vector2i = _get_origin_cell()
	if is_instance_valid(GameManager):
		for entry in GameManager.placed_buildings:
			var e_bid: String = str(entry.get("building_id", ""))
			var e_cell: Variant = entry.get("cell", Vector2i(-999, -999))
			if e_bid == fallback_bid and e_cell is Vector2i and (e_cell as Vector2i) == origin:
				var e_iid: String = str(entry.get("instance_id", ""))
				if not e_iid.is_empty():
					return e_iid
	return fallback_bid


func _get_branch_suffix(bid: String, iid: String) -> String:
	if not is_instance_valid(GameManager):
		return ""
	var matching_iids: Array[String] = []
	for entry in GameManager.placed_buildings:
		if str(entry.get("building_id", "")) == bid:
			var e_iid: String = str(entry.get("instance_id", ""))
			if e_iid.is_empty():
				e_iid = bid
			if not matching_iids.has(e_iid):
				matching_iids.append(e_iid)
	if matching_iids.size() <= 1:
		return ""
	var idx: int = matching_iids.find(iid)
	if idx >= 0:
		return " #%d" % (idx + 1)
	return ""


func _get_current_level(instance_id: String) -> int:
	if is_instance_valid(GameManager) and GameManager.shop_levels.has(instance_id):
		return GameManager.get_shop_level(instance_id)
	if _building_node != null and is_instance_valid(_building_node):
		var raw_lv: Variant = _building_node.get("level")
		if typeof(raw_lv) == TYPE_INT:
			return maxi(1, int(raw_lv))
	if is_instance_valid(GameManager):
		return GameManager.get_shop_level(instance_id)
	return 1


func _get_fever_remaining(instance_id: String) -> float:
	if is_instance_valid(GameManager) and GameManager.fever_timers.has(instance_id):
		return float(GameManager.fever_timers.get(instance_id, 0.0))
	return 0.0


func _get_node_is_fever() -> bool:
	if _building_node == null or not is_instance_valid(_building_node):
		return false
	var raw: Variant = _building_node.get("is_fever")
	return bool(raw) if typeof(raw) == TYPE_BOOL else false


func _load_building_thumbnail(building_id: String) -> Texture2D:
	var core_path: String = "%s%s.png" % [BUILDING_TEXTURE_DIR, building_id]
	var tex: Texture2D = StorybookUI.load_icon(core_path, 96)
	if tex != null:
		return tex
	if is_instance_valid(PackLoader):
		var pack_path: String = PackLoader.get_texture_path(building_id)
		if pack_path != "":
			var pack_icon: Texture2D = StorybookUI.load_icon(pack_path, 96)
			if pack_icon != null:
				return pack_icon
		var pack_tex: Texture2D = PackLoader.get_texture(building_id)
		if pack_tex != null:
			return pack_tex
	var fallback_path: String = "res://packs/pack_dogs/assets/%s.png" % building_id
	return StorybookUI.load_icon(fallback_path, 96)


func _load_species_avatar(species_id: String) -> Texture2D:
	var core_path: String = "%s%s.png" % [SPECIES_TEXTURE_DIR, species_id]
	var tex: Texture2D = StorybookUI.load_icon(core_path, 66)
	if tex != null:
		return tex
	if is_instance_valid(PackLoader):
		var pack_path: String = PackLoader.get_texture_path(species_id)
		if pack_path != "":
			var pack_icon: Texture2D = StorybookUI.load_icon(pack_path, 66)
			if pack_icon != null:
				return pack_icon
		var pack_tex: Texture2D = PackLoader.get_texture(species_id)
		if pack_tex != null:
			return pack_tex
	return null
