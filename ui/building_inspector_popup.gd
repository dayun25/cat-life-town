class_name BuildingInspectorPopup
extends Control

## 建筑详情与策略经营面板（竖屏 9:16 暖绘本弹窗）
## 展示收益明细、等级/店员/商圈组合/热潮倍率、驻店员工切换、一键升级以及进店营业/收取物资入口。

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

# Header widgets
var _thumb_rect: TextureRect
var _title_label: Label
var _category_pill: PanelContainer
var _category_label: Label
var _fever_header_pill: PanelContainer
var _fever_header_label: Label
var _close_btn: Button

# Income & multipliers widgets
var _total_mult_label: Label
var _base_income_hbox: HBoxContainer
var _effective_income_label: Label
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


func setup(b_node: Node2D) -> void:
	_building_node = b_node
	if _built:
		_refresh_view()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_built = true
	_connect_live_signals()
	_refresh_view()
	modulate.a = 0.0
	var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(self, "modulate:a", 1.0, 0.14)


func _connect_live_signals() -> void:
	if is_instance_valid(EconomyManager):
		EconomyManager.resources_changed.connect(_on_resources_changed)
	if is_instance_valid(GameManager):
		GameManager.shop_level_changed.connect(_on_shop_level_changed)
		GameManager.fever_updated.connect(_on_fever_updated)
	if is_instance_valid(ResidentManager):
		ResidentManager.staff_assignments_changed.connect(_on_external_state_changed)
		if ResidentManager.has_signal("resident_instances_changed"):
			ResidentManager.resident_instances_changed.connect(_on_external_state_changed)
	if is_instance_valid(SynergyManager):
		SynergyManager.synergies_updated.connect(_on_external_state_changed)
	if is_instance_valid(RecipeManager):
		RecipeManager.recipes_updated.connect(_on_external_state_changed)


func _on_resources_changed(_coins: int, _fish: int, _fame: int) -> void:
	if _built and not _closing:
		_refresh_view()


func _on_shop_level_changed(building_id: String, _new_level: int) -> void:
	if not _built or _closing:
		return
	var b_data: BuildingData = _get_building_data()
	if b_data != null and b_data.building_id == building_id:
		_refresh_view()


func _on_fever_updated(building_id: String, _remaining_sec: float) -> void:
	if not _built or _closing:
		return
	var b_data: BuildingData = _get_building_data()
	if b_data != null and b_data.building_id == building_id:
		_refresh_view()


func _on_external_state_changed() -> void:
	if _built and not _closing:
		_refresh_view()


func _build_ui() -> void:
	# 半透明暖棕遮罩（点击空白处关闭弹窗）
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color("#3A2719", 0.58)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(_on_backdrop_input)
	add_child(backdrop)

	# 竖屏居中限宽安全区容器（最大宽度 960px）
	var safe_margin := MarginContainer.new()
	safe_margin.name = "SafeMargin"
	safe_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	safe_margin.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(safe_margin)
	SafeAreaHelper.apply_to_control(safe_margin, 28.0, 88.0, -28.0, -88.0, 960.0)

	var center_vbox := VBoxContainer.new()
	center_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	center_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	safe_margin.add_child(center_vbox)

	# 主体暖绘本弹窗卡片
	var card := PanelContainer.new()
	card.name = "InspectorCard"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_CREAM, StorybookUI.COL_INK, 4, 28, 24.0, 22.0, 8)
	)
	center_vbox.add_child(card)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 16)
	card.add_child(root_vbox)

	# 1. 顶部建筑头栏
	_build_header_section(root_vbox)

	# 2. 收益与加成明细卡片
	_build_income_section(root_vbox)

	# 3. 驻店员工卡片
	_build_staff_section(root_vbox)

	# 4. 底部操作区（升级 + 主行动按钮 / 装潢提示）
	_build_action_section(root_vbox)


func _build_header_section(parent: VBoxContainer) -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	parent.add_child(header)

	# 建筑缩略图画框
	var thumb_frame := PanelContainer.new()
	thumb_frame.custom_minimum_size = Vector2(116.0, 116.0)
	thumb_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	thumb_frame.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_CREAM_SOFT, StorybookUI.COL_WOOD, 3, 20, 8.0, 8.0, 2)
	)
	header.add_child(thumb_frame)

	_thumb_rect = TextureRect.new()
	_thumb_rect.custom_minimum_size = Vector2(96.0, 96.0)
	_thumb_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_thumb_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb_frame.add_child(_thumb_rect)

	# 名称、等级与分类徽章
	var info_vbox := VBoxContainer.new()
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info_vbox.add_theme_constant_override("separation", 8)
	header.add_child(info_vbox)

	_title_label = Label.new()
	_title_label.name = "TitleLabel"
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_title_label.add_theme_font_size_override("font_size", 34)
	info_vbox.add_child(_title_label)

	var badges_row := HBoxContainer.new()
	badges_row.add_theme_constant_override("separation", 10)
	info_vbox.add_child(badges_row)

	_category_pill = PanelContainer.new()
	_category_pill.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_CREAM_DARK, StorybookUI.COL_WOOD, 2, 12, 12.0, 4.0, 0)
	)
	badges_row.add_child(_category_pill)

	_category_label = Label.new()
	_category_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_category_label.add_theme_font_size_override("font_size", 20)
	_category_pill.add_child(_category_label)

	_fever_header_pill = PanelContainer.new()
	_fever_header_pill.visible = false
	_fever_header_pill.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#FFE3D3"), StorybookUI.COL_CORAL_DARK, 2, 12, 12.0, 4.0, 0)
	)
	badges_row.add_child(_fever_header_pill)

	_fever_header_label = Label.new()
	_fever_header_label.text = "🔥 热潮 ×2"
	_fever_header_label.add_theme_color_override("font_color", StorybookUI.COL_CORAL_DARK)
	_fever_header_label.add_theme_font_size_override("font_size", 20)
	_fever_header_pill.add_child(_fever_header_label)

	# 关闭按钮
	_close_btn = Button.new()
	_close_btn.name = "CloseButton"
	_close_btn.text = "关闭"
	_close_btn.custom_minimum_size = Vector2(114.0, 60.0)
	_close_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_close_btn.add_theme_font_size_override("font_size", 24)
	StorybookUI.style_cta_button(_close_btn, "cream", 16)
	_close_btn.pressed.connect(_close_popup)
	header.add_child(_close_btn)


func _build_income_section(parent: VBoxContainer) -> void:
	var income_card := PanelContainer.new()
	income_card.name = "IncomeCard"
	income_card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_CREAM_SOFT, StorybookUI.COL_WOOD, 2, 20, 18.0, 16.0, 2)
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
	section_title.text = "收益与经营加成"
	section_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	section_title.add_theme_color_override("font_color", StorybookUI.COL_INK)
	section_title.add_theme_font_size_override("font_size", 24)
	top_row.add_child(section_title)

	var mult_pill := PanelContainer.new()
	mult_pill.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#FFF1D2"), StorybookUI.COL_GOLD_DARK, 2, 12, 12.0, 4.0, 0)
	)
	top_row.add_child(mult_pill)

	_total_mult_label = Label.new()
	_total_mult_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_total_mult_label.add_theme_font_size_override("font_size", 20)
	mult_pill.add_child(_total_mult_label)

	# 基础产出 + 当前综合产出
	var rate_row := HBoxContainer.new()
	rate_row.add_theme_constant_override("separation", 12)
	vbox.add_child(rate_row)

	_base_income_hbox = HBoxContainer.new()
	_base_income_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_base_income_hbox.add_theme_constant_override("separation", 8)
	rate_row.add_child(_base_income_hbox)

	_effective_income_label = Label.new()
	_effective_income_label.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK)
	_effective_income_label.add_theme_font_size_override("font_size", 21)
	rate_row.add_child(_effective_income_label)

	# 等级 / 店员 / 热潮明细
	_level_bonus_label = Label.new()
	_level_bonus_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_level_bonus_label.add_theme_font_size_override("font_size", 20)
	vbox.add_child(_level_bonus_label)

	_staff_bonus_label = Label.new()
	_staff_bonus_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_staff_bonus_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_staff_bonus_label.add_theme_font_size_override("font_size", 20)
	vbox.add_child(_staff_bonus_label)

	_fever_detail_label = Label.new()
	_fever_detail_label.visible = false
	_fever_detail_label.add_theme_color_override("font_color", StorybookUI.COL_CORAL_DARK)
	_fever_detail_label.add_theme_font_size_override("font_size", 20)
	vbox.add_child(_fever_detail_label)

	# 细分割线
	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(0.0, 2.0)
	divider.color = Color("#E4D1B4")
	vbox.add_child(divider)

	# 商圈组合加成区
	_synergy_header_label = Label.new()
	_synergy_header_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_synergy_header_label.add_theme_font_size_override("font_size", 22)
	vbox.add_child(_synergy_header_label)

	_synergy_list_vbox = VBoxContainer.new()
	_synergy_list_vbox.name = "SynergyList"
	_synergy_list_vbox.add_theme_constant_override("separation", 8)
	vbox.add_child(_synergy_list_vbox)


func _build_staff_section(parent: VBoxContainer) -> void:
	_staff_row_panel = PanelContainer.new()
	_staff_row_panel.name = "StaffRow"
	_staff_row_panel.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#FFFDF8"), StorybookUI.COL_WOOD_LIGHT, 2, 20, 16.0, 12.0, 2)
	)
	parent.add_child(_staff_row_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 14)
	_staff_row_panel.add_child(hbox)

	var avatar_box := PanelContainer.new()
	avatar_box.custom_minimum_size = Vector2(82.0, 82.0)
	avatar_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	avatar_box.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_CREAM_SOFT, StorybookUI.COL_WOOD_LIGHT, 2, 16, 6.0, 6.0, 0)
	)
	hbox.add_child(avatar_box)

	_staff_avatar_rect = TextureRect.new()
	_staff_avatar_rect.custom_minimum_size = Vector2(66.0, 66.0)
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
	_staff_name_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_staff_name_label.add_theme_font_size_override("font_size", 24)
	info_vbox.add_child(_staff_name_label)

	_staff_desc_label = Label.new()
	_staff_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_staff_desc_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_staff_desc_label.add_theme_font_size_override("font_size", 19)
	info_vbox.add_child(_staff_desc_label)

	_switch_staff_btn = Button.new()
	_switch_staff_btn.name = "SwitchStaffButton"
	_switch_staff_btn.text = "切换店员"
	_switch_staff_btn.custom_minimum_size = Vector2(154.0, 60.0)
	_switch_staff_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_switch_staff_btn.add_theme_font_size_override("font_size", 22)
	StorybookUI.style_cta_button(_switch_staff_btn, "wood", 16)
	_switch_staff_btn.pressed.connect(_on_switch_staff_pressed)
	hbox.add_child(_switch_staff_btn)


func _build_action_section(parent: VBoxContainer) -> void:
	var action_vbox := VBoxContainer.new()
	action_vbox.name = "ActionRow"
	action_vbox.add_theme_constant_override("separation", 12)
	parent.add_child(action_vbox)

	var top_action_hbox := HBoxContainer.new()
	top_action_hbox.add_theme_constant_override("separation", 12)
	action_vbox.add_child(top_action_hbox)

	_upgrade_btn = Button.new()
	_upgrade_btn.name = "UpgradeButton"
	_upgrade_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_upgrade_btn.custom_minimum_size = Vector2(0.0, 74.0)
	_upgrade_btn.add_theme_font_size_override("font_size", 24)
	_upgrade_btn.icon = StorybookUI.load_icon(ICON_COIN_FISH, 30)
	StorybookUI.style_cta_button(_upgrade_btn, "gold", 18)
	_upgrade_btn.pressed.connect(_on_upgrade_pressed)
	top_action_hbox.add_child(_upgrade_btn)

	_recipe_btn = Button.new()
	_recipe_btn.name = "RecipeBookButton"
	_recipe_btn.visible = false
	_recipe_btn.custom_minimum_size = Vector2(210.0, 74.0)
	_recipe_btn.add_theme_font_size_override("font_size", 23)
	_recipe_btn.text = "菜谱研发"
	StorybookUI.style_cta_button(_recipe_btn, "mint", 18)
	_recipe_btn.pressed.connect(_on_recipe_btn_pressed)
	top_action_hbox.add_child(_recipe_btn)

	_primary_cta_btn = Button.new()
	_primary_cta_btn.name = "PrimaryCtaButton"
	_primary_cta_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_primary_cta_btn.custom_minimum_size = Vector2(0.0, 84.0)
	_primary_cta_btn.add_theme_font_size_override("font_size", 28)
	_primary_cta_btn.pressed.connect(_on_primary_cta_pressed)
	action_vbox.add_child(_primary_cta_btn)

	_cozy_note_panel = PanelContainer.new()
	_cozy_note_panel.name = "CozyNotePanel"
	_cozy_note_panel.visible = false
	_cozy_note_panel.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#E3F4E8"), StorybookUI.COL_MINT_DARK, 2, 18, 18.0, 14.0, 2)
	)
	action_vbox.add_child(_cozy_note_panel)

	_cozy_note_label = Label.new()
	_cozy_note_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cozy_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cozy_note_label.add_theme_color_override("font_color", Color("#2D6B46"))
	_cozy_note_label.add_theme_font_size_override("font_size", 22)
	_cozy_note_panel.add_child(_cozy_note_label)


func _refresh_view() -> void:
	if not _built:
		return
	var b_data: BuildingData = _get_building_data()
	if b_data == null:
		return

	var bid: String = b_data.building_id
	var origin_cell: Vector2i = _get_origin_cell()
	var current_lv: int = _get_current_level(bid)

	# 1. Header
	_thumb_rect.texture = _load_building_thumbnail(bid)
	_title_label.text = "%s  Lv.%d" % [b_data.display_name, current_lv]
	_apply_category_badge(b_data.category)

	var fever_sec: float = _get_fever_remaining(bid)
	var is_fever: bool = fever_sec > 0.0 or _get_node_is_fever()
	_fever_header_pill.visible = is_fever
	if is_fever:
		_fever_header_label.text = "🔥 热潮 ×2"

	# 2. Income & multipliers
	var level_mult: float = 1.0 + float(maxi(0, current_lv - 1)) * LEVEL_BONUS_STEP
	var level_pct: int = int(round((level_mult - 1.0) * 100.0))
	var staff_mult: float = ResidentManager.get_shop_talent_multiplier(bid) if is_instance_valid(ResidentManager) else 1.0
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

	_total_mult_label.text = "综合倍率 ×%.2f" % combined_mult
	_rebuild_base_income_row(b_data, combined_mult)

	if has_recipes and rep_stars > 0:
		_level_bonus_label.text = "• 等级 Lv.%d（+%d%%） · 菜谱口碑 %d★（+%d%%）" % [current_lv, level_pct, rep_stars, recipe_pct]
	else:
		_level_bonus_label.text = "• 等级加成：Lv.%d（+%d%%）" % [current_lv, level_pct]

	var assigned: SpeciesData = ResidentManager.get_assigned_species(bid) if is_instance_valid(ResidentManager) else null
	if assigned != null:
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

	# 商圈组合加成区
	_synergy_header_label.text = "商圈组合加成（+%d%%）" % synergy_pct if synergy_pct > 0 else "商圈组合加成（未激活）"
	_rebuild_synergy_badges(b_data, origin_cell, active_synergies)

	# 3. Staff row
	_refresh_staff_row(bid, assigned, staff_pct)

	# 4. Action row
	_refresh_action_row(b_data, current_lv)


func _rebuild_base_income_row(b_data: BuildingData, combined_mult: float) -> void:
	for child in _base_income_hbox.get_children():
		child.queue_free()

	var eff_parts: Array[String] = []
	if b_data.coins_per_minute > 0.0:
		_add_income_chip(_base_income_hbox, ICON_COIN_FISH, "基础 %.0f 小鱼干/分" % b_data.coins_per_minute)
		eff_parts.append("%.1f 小鱼干/分" % (b_data.coins_per_minute * combined_mult))
	if b_data.fish_per_minute > 0.0:
		_add_income_chip(_base_income_hbox, ICON_FRESH_FISH, "基础 %.1f 鲜鱼/分" % b_data.fish_per_minute)
		eff_parts.append("%.1f 鲜鱼/分" % (b_data.fish_per_minute * combined_mult))

	if eff_parts.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "基础产出：环境与商圈增益建筑"
		empty_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
		empty_lbl.add_theme_font_size_override("font_size", 20)
		_base_income_hbox.add_child(empty_lbl)
		_effective_income_label.text = ""
	else:
		_effective_income_label.text = "当前约 %s" % " · ".join(eff_parts)


func _add_income_chip(parent: HBoxContainer, icon_path: String, text_val: String) -> void:
	var tex: Texture2D = StorybookUI.load_icon(icon_path, 28)
	if tex != null:
		var icon_rect := TextureRect.new()
		icon_rect.texture = tex
		icon_rect.custom_minimum_size = Vector2(28.0, 28.0)
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		parent.add_child(icon_rect)

	var lbl := Label.new()
	lbl.text = text_val
	lbl.add_theme_color_override("font_color", StorybookUI.COL_INK)
	lbl.add_theme_font_size_override("font_size", 21)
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
		name_lbl.add_theme_color_override("font_color", Color("#266641"))
		name_lbl.add_theme_font_size_override("font_size", 21)
		pill_vbox.add_child(name_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = str(combo.get("desc", ""))
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_color_override("font_color", Color("#3E6E52"))
		desc_lbl.add_theme_font_size_override("font_size", 18)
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
	hint_lbl.add_theme_font_size_override("font_size", 19)
	hint_pill.add_child(hint_lbl)
	_synergy_list_vbox.add_child(hint_pill)


func _get_provider_synergy_hint(b_data: BuildingData) -> String:
	match b_data.building_id:
		"producer_pier":
			return "💡 周边 3 格内的猫饭馆 / 烤鱼摊可获得【鲜味直达 +15%】加成"
		"producer_garden":
			return "💡 周边 3 格内的鲜食猫饭馆可获得【田园现采 +15%】加成"
		"decor_cat_tree":
			return "💡 为周边 3 格店铺提供【人气商圈 +12%】加成，洗护屋额外触发【治愈转角 +20%】"
		"housing_cat_house":
			return "💡 周边 3 格内的蓬松洗护屋可获得【治愈转角 +20%】加成"
		_:
			return "💡 调整建筑排布，靠近喷泉或互补店铺可点亮商圈组合加成"


func _refresh_staff_row(bid: String, assigned: SpeciesData, staff_pct: int) -> void:
	if assigned != null:
		var sp_tex: Texture2D = _load_species_avatar(assigned.species_id)
		_staff_avatar_rect.texture = sp_tex if sp_tex != null else StorybookUI.load_icon(ICON_CAT_PAW, 56)
		_staff_avatar_rect.modulate = Color.WHITE
		var inst: ResidentInstance = ResidentManager.get_assigned_instance(bid) if is_instance_valid(ResidentManager) else null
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


func _refresh_action_row(b_data: BuildingData, current_lv: int) -> void:
	var bid: String = b_data.building_id
	var upgrade_cost: int = GameManager.get_upgrade_cost(bid) if is_instance_valid(GameManager) else -1
	if upgrade_cost >= 0:
		_upgrade_btn.disabled = false
		_upgrade_btn.text = "升级 Lv.%d (%d)" % [current_lv + 1, upgrade_cost]
		StorybookUI.style_cta_button(_upgrade_btn, "gold", 18)
	else:
		_upgrade_btn.disabled = true
		_upgrade_btn.text = "已满级 Lv.%d" % current_lv
		StorybookUI.style_cta_button(_upgrade_btn, "cream", 18)

	var has_recipes: bool = RecipeCatalog.get_shop_ids().has(bid)
	_recipe_btn.visible = has_recipes
	if has_recipes and is_instance_valid(RecipeManager):
		var unlocked_cnt: int = RecipeManager.get_unlocked_count(bid)
		var total_cnt: int = RecipeCatalog.get_recipes_for_shop(bid).size()
		_recipe_btn.text = "菜谱 (%d/%d)" % [unlocked_cnt, total_cnt]

	if b_data.minigame_scene_path != "":
		_primary_cta_btn.visible = true
		_cozy_note_panel.visible = false
		_primary_cta_btn.text = "亲自进店营业！"
		_primary_cta_btn.icon = StorybookUI.load_icon(ICON_BELL_SERVE, 36)
		StorybookUI.style_cta_button(_primary_cta_btn, "coral", 20)
	elif b_data.category == "producer":
		_primary_cta_btn.visible = true
		_cozy_note_panel.visible = false
		_primary_cta_btn.text = "收取产区物资"
		_primary_cta_btn.icon = StorybookUI.load_icon(ICON_FRESH_FISH, 34)
		StorybookUI.style_cta_button(_primary_cta_btn, "mint", 20)
	elif b_data.building_id == "housing_cat_house":
		_primary_cta_btn.visible = false
		_cozy_note_panel.visible = true
		_cozy_note_label.text = "提供 +4 居民床位，并让休息中的小猫体力恢复翻倍！"
	else:
		_primary_cta_btn.visible = false
		_cozy_note_panel.visible = true
		_cozy_note_label.text = "为周边 3 格店铺提供【人气商圈 +12%】加成！"


func _apply_category_badge(category: String) -> void:
	var badge_text: String = "小镇建筑"
	var bg_col: Color = StorybookUI.COL_CREAM_DARK
	var border_col: Color = StorybookUI.COL_WOOD
	match category:
		"shop":
			badge_text = "经营店铺"
			bg_col = Color("#FFE6D8")
			border_col = StorybookUI.COL_CORAL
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
		StorybookUI.make_panel_box(bg_col, border_col, 2, 12, 12.0, 4.0, 0)
	)


func _on_upgrade_pressed() -> void:
	var b_data: BuildingData = _get_building_data()
	if b_data == null or not is_instance_valid(GameManager):
		return
	var bid: String = b_data.building_id
	var cost: int = GameManager.get_upgrade_cost(bid)
	if cost < 0:
		return
	if GameManager.upgrade_shop(bid):
		if is_instance_valid(AudioManager):
			AudioManager.play_sfx("build_place", -1.0, 0.04)
		var new_lv: int = GameManager.get_shop_level(bid)
		GameManager.show_toast("「%s」成功升级至 Lv.%d！" % [b_data.display_name, new_lv])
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
			_close_popup(true)


func _close_popup(play_sfx: bool = true) -> void:
	if _closing:
		return
	_closing = true
	if play_sfx and is_instance_valid(AudioManager):
		AudioManager.play_sfx("ui_click")
	closed.emit()
	queue_free()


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


func _get_current_level(building_id: String) -> int:
	if is_instance_valid(GameManager) and GameManager.shop_levels.has(building_id):
		return GameManager.get_shop_level(building_id)
	if _building_node != null and is_instance_valid(_building_node):
		var raw_lv: Variant = _building_node.get("level")
		if typeof(raw_lv) == TYPE_INT:
			return maxi(1, int(raw_lv))
	return 1


func _get_fever_remaining(building_id: String) -> float:
	if is_instance_valid(GameManager) and GameManager.fever_timers.has(building_id):
		return float(GameManager.fever_timers.get(building_id, 0.0))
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
