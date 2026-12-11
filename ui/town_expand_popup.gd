class_name TownExpandPopup
extends Control

## 小镇阶梯扩建弹窗（竖屏 9:16 暖绘本风格）
## 展示当前小镇版图（14×14 / 16×16 / 18×18）、下一档扩建条件与新增地块明细，
## 支持点击「确认扩建土地」发出 expand_confirmed(next_size, cost)，以及 18×18 满级庆祝态。

signal expand_confirmed(next_size: int, cost: int)
signal closed()

const ISO_GROUND_SCRIPT := preload("res://world/iso_ground.gd")
const ICON_COIN_FISH := "res://assets/textures/ui/icon_coin_fish.png"
const ICON_MASSAGE := "res://assets/textures/buildings/shop_massage.png"
const ICON_CATNIP_CAFE := "res://assets/textures/buildings/shop_catnip_cafe.png"

const TIER_MILESTONES: Array[Dictionary] = [
	{"size": 20, "label": "20×20\n海滨小镇"},
	{"size": 24, "label": "24×24\n外环街区"},
	{"size": 28, "label": "28×28\n萌宠都市"},
]

var _current_map_size: int = 20
var _mayor_level: int = 1
var _next_size: int = 0
var _next_cost: int = 0
var _next_required_level: int = 1
var _built: bool = false
var _closing: bool = false

# Header widgets
var _current_size_label: Label
var _close_btn: Button

# Stepper widgets
var _step_pills: Array[PanelContainer] = []
var _step_labels: Array[Label] = []

# Upgrade content widgets
var _upgrade_section: VBoxContainer
var _tier_title_label: Label
var _plot_summary_label: Label
var _perk_desc_label: Label
var _rank_req_label: Label
var _rank_status_label: Label
var _cost_req_label: Label
var _cost_status_label: Label
var _hint_label: Label

# Maxed celebration widgets
var _max_section: VBoxContainer
var _max_stats_label: Label

# Footer buttons
var _cancel_btn: Button
var _confirm_btn: Button


func setup(current_map_size: int, mayor_level: int) -> void:
	_current_map_size = _normalize_map_size(current_map_size)
	_mayor_level = maxi(1, mayor_level)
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


func _exit_tree() -> void:
	if is_instance_valid(EconomyManager) and EconomyManager.resources_changed.is_connected(_on_resources_changed):
		EconomyManager.resources_changed.disconnect(_on_resources_changed)


func _connect_live_signals() -> void:
	if is_instance_valid(EconomyManager) and not EconomyManager.resources_changed.is_connected(_on_resources_changed):
		EconomyManager.resources_changed.connect(_on_resources_changed)


func _on_resources_changed(_coins: int, _fish: int, _fame: int) -> void:
	if _built and not _closing:
		_refresh_view()


func _normalize_map_size(raw_size: int) -> int:
	if raw_size >= 28:
		return 28
	if raw_size >= 24:
		return 24
	return 20


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color("#3A2719", 0.58)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(_on_backdrop_input)
	add_child(backdrop)

	var margin := MarginContainer.new()
	margin.name = "SafeMargin"
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(margin)
	SafeAreaHelper.apply_to_control(margin, 28.0, 96.0, -28.0, -96.0, 940.0)

	var center_vbox := VBoxContainer.new()
	center_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	center_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_child(center_vbox)

	var card := PanelContainer.new()
	card.name = "ExpandCard"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_CREAM, StorybookUI.COL_INK, 4, 28, 26.0, 24.0, 8)
	)
	center_vbox.add_child(card)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 18)
	card.add_child(root_vbox)

	# 1. Header bar
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	root_vbox.add_child(header)

	var title_vbox := VBoxContainer.new()
	title_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vbox.add_theme_constant_override("separation", 4)
	header.add_child(title_vbox)

	var title_lbl := Label.new()
	title_lbl.text = "小镇土地扩建规划"
	title_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK)
	title_lbl.add_theme_font_size_override("font_size", 36)
	title_vbox.add_child(title_lbl)

	_current_size_label = Label.new()
	_current_size_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_current_size_label.add_theme_font_size_override("font_size", 22)
	title_vbox.add_child(_current_size_label)

	_close_btn = Button.new()
	_close_btn.name = "CloseButton"
	_close_btn.text = "✕"
	_close_btn.custom_minimum_size = Vector2(64.0, 64.0)
	_close_btn.add_theme_font_size_override("font_size", 28)
	StorybookUI.style_cta_button(_close_btn, "cream", 20)
	_close_btn.pressed.connect(_close_popup)
	header.add_child(_close_btn)

	# 2. Tier progression stepper (14×14 -> 16×16 -> 18×18)
	var stepper_row := HBoxContainer.new()
	stepper_row.add_theme_constant_override("separation", 10)
	stepper_row.alignment = BoxContainer.ALIGNMENT_CENTER
	root_vbox.add_child(stepper_row)

	_step_pills.clear()
	_step_labels.clear()
	for idx in range(TIER_MILESTONES.size()):
		if idx > 0:
			var arrow := Label.new()
			arrow.text = "➜"
			arrow.add_theme_color_override("font_color", StorybookUI.COL_WOOD)
			arrow.add_theme_font_size_override("font_size", 26)
			stepper_row.add_child(arrow)

		var pill := PanelContainer.new()
		pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pill.custom_minimum_size = Vector2(0.0, 74.0)
		stepper_row.add_child(pill)

		var lbl := Label.new()
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 20)
		pill.add_child(lbl)

		_step_pills.append(pill)
		_step_labels.append(lbl)

	# 3. Expandable tier details section
	_upgrade_section = VBoxContainer.new()
	_upgrade_section.name = "UpgradeSection"
	_upgrade_section.add_theme_constant_override("separation", 14)
	root_vbox.add_child(_upgrade_section)

	var hero_panel := PanelContainer.new()
	hero_panel.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_CREAM_SOFT, StorybookUI.COL_WOOD, 3, 22, 20.0, 18.0, 3)
	)
	_upgrade_section.add_child(hero_panel)

	var hero_vbox := VBoxContainer.new()
	hero_vbox.add_theme_constant_override("separation", 10)
	hero_panel.add_child(hero_vbox)

	_tier_title_label = Label.new()
	_tier_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tier_title_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_tier_title_label.add_theme_font_size_override("font_size", 28)
	hero_vbox.add_child(_tier_title_label)

	_plot_summary_label = Label.new()
	_plot_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_plot_summary_label.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK)
	_plot_summary_label.add_theme_font_size_override("font_size", 23)
	hero_vbox.add_child(_plot_summary_label)

	_perk_desc_label = Label.new()
	_perk_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_perk_desc_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_perk_desc_label.add_theme_font_size_override("font_size", 20)
	hero_vbox.add_child(_perk_desc_label)

	# Shop showcase strip (shows Phase-2 flagship shops that fit great on new land)
	var showcase_row := HBoxContainer.new()
	showcase_row.add_theme_constant_override("separation", 12)
	hero_vbox.add_child(showcase_row)
	showcase_row.add_child(_make_shop_preview_chip(ICON_MASSAGE, "踩奶按摩馆", "全城回体 +50%"))
	showcase_row.add_child(_make_shop_preview_chip(ICON_CATNIP_CAFE, "猫薄荷咖啡馆", "高客单价营收"))

	# Requirements card (Mayor Rank + Coin Cost)
	var req_panel := PanelContainer.new()
	req_panel.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#FAF0DC"), StorybookUI.COL_WOOD_LIGHT, 2, 20, 20.0, 16.0, 2)
	)
	_upgrade_section.add_child(req_panel)

	var req_vbox := VBoxContainer.new()
	req_vbox.add_theme_constant_override("separation", 12)
	req_panel.add_child(req_vbox)

	var rank_row := HBoxContainer.new()
	rank_row.add_theme_constant_override("separation", 10)
	req_vbox.add_child(rank_row)

	_rank_req_label = Label.new()
	_rank_req_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rank_req_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_rank_req_label.add_theme_font_size_override("font_size", 23)
	rank_row.add_child(_rank_req_label)

	_rank_status_label = Label.new()
	_rank_status_label.add_theme_font_size_override("font_size", 22)
	rank_row.add_child(_rank_status_label)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(0.0, 2.0)
	divider.color = Color("#E2CBA7")
	req_vbox.add_child(divider)

	var cost_row := HBoxContainer.new()
	cost_row.add_theme_constant_override("separation", 10)
	req_vbox.add_child(cost_row)

	var coin_icon := TextureRect.new()
	coin_icon.custom_minimum_size = Vector2(30.0, 30.0)
	coin_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var coin_tex := StorybookUI.load_icon(ICON_COIN_FISH, 36)
	if coin_tex != null:
		coin_icon.texture = coin_tex
	cost_row.add_child(coin_icon)

	_cost_req_label = Label.new()
	_cost_req_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cost_req_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_cost_req_label.add_theme_font_size_override("font_size", 23)
	cost_row.add_child(_cost_req_label)

	_cost_status_label = Label.new()
	_cost_status_label.add_theme_font_size_override("font_size", 22)
	cost_row.add_child(_cost_status_label)

	_hint_label = Label.new()
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.add_theme_color_override("font_color", StorybookUI.COL_CORAL_DARK)
	_hint_label.add_theme_font_size_override("font_size", 20)
	_upgrade_section.add_child(_hint_label)

	# 4. Max-expanded celebration state (18×18)
	_max_section = VBoxContainer.new()
	_max_section.name = "MaxCelebrationSection"
	_max_section.add_theme_constant_override("separation", 14)
	_max_section.visible = false
	root_vbox.add_child(_max_section)

	var max_panel := PanelContainer.new()
	max_panel.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#FFF2D4"), StorybookUI.COL_GOLD_DARK, 3, 24, 24.0, 24.0, 4)
	)
	_max_section.add_child(max_panel)

	var max_vbox := VBoxContainer.new()
	max_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	max_vbox.add_theme_constant_override("separation", 12)
	max_panel.add_child(max_vbox)

	var trophy_lbl := Label.new()
	trophy_lbl.text = "✨ 海滨大都市版图已全面竣工 ✨"
	trophy_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	trophy_lbl.add_theme_color_override("font_color", StorybookUI.COL_GOLD_DARK)
	trophy_lbl.add_theme_font_size_override("font_size", 30)
	max_vbox.add_child(trophy_lbl)

	var celeb_sub := Label.new()
	celeb_sub.text = "恭喜镇长！猫咪生活小镇已扩建至最高规格 28×28，北街、东环大道与双桥南岸全线贯通，所有名店、民宅与跨区温泉都能尽情布局啦！"
	celeb_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	celeb_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	celeb_sub.add_theme_color_override("font_color", StorybookUI.COL_INK)
	celeb_sub.add_theme_font_size_override("font_size", 22)
	max_vbox.add_child(celeb_sub)

	_max_stats_label = Label.new()
	_max_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_max_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_max_stats_label.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK)
	_max_stats_label.add_theme_font_size_override("font_size", 22)
	max_vbox.add_child(_max_stats_label)

	# 5. Footer action buttons
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 14)
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	root_vbox.add_child(footer)

	_cancel_btn = Button.new()
	_cancel_btn.name = "CancelExpandButton"
	_cancel_btn.text = "稍后再说"
	_cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cancel_btn.custom_minimum_size = Vector2(0.0, 76.0)
	_cancel_btn.add_theme_font_size_override("font_size", 26)
	StorybookUI.style_cta_button(_cancel_btn, "wood", 20)
	_cancel_btn.pressed.connect(_close_popup)
	footer.add_child(_cancel_btn)

	_confirm_btn = Button.new()
	_confirm_btn.name = "ConfirmExpandButton"
	_confirm_btn.text = "确认扩建土地"
	_confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_btn.size_flags_stretch_ratio = 1.65
	_confirm_btn.custom_minimum_size = Vector2(0.0, 76.0)
	_confirm_btn.add_theme_font_size_override("font_size", 28)
	StorybookUI.style_cta_button(_confirm_btn, "mint", 20)
	_confirm_btn.pressed.connect(_on_confirm_pressed)
	footer.add_child(_confirm_btn)


func _make_shop_preview_chip(tex_path: String, title_text: String, sub_text: String) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chip.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_CREAM, StorybookUI.COL_WOOD_LIGHT, 2, 16, 12.0, 10.0, 0)
	)
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	chip.add_child(hbox)

	var thumb := TextureRect.new()
	thumb.custom_minimum_size = Vector2(64.0, 64.0)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if ResourceLoader.exists(tex_path):
		thumb.texture = load(tex_path) as Texture2D
	hbox.add_child(thumb)

	var text_v := VBoxContainer.new()
	text_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_v.alignment = BoxContainer.ALIGNMENT_CENTER
	text_v.add_theme_constant_override("separation", 2)
	hbox.add_child(text_v)

	var t_lbl := Label.new()
	t_lbl.text = title_text
	t_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK)
	t_lbl.add_theme_font_size_override("font_size", 20)
	text_v.add_child(t_lbl)

	var s_lbl := Label.new()
	s_lbl.text = sub_text
	s_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	s_lbl.add_theme_font_size_override("font_size", 17)
	text_v.add_child(s_lbl)

	return chip


func _refresh_view() -> void:
	if not _built:
		return

	var current_plots: int = ISO_GROUND_SCRIPT.count_buildable_grass(_current_map_size)
	_current_size_label.text = "当前小镇规模：%d×%d（%d 格可建草坪）" % [_current_map_size, _current_map_size, current_plots]

	# Refresh stepper pills
	for i in range(TIER_MILESTONES.size()):
		var tier_size: int = int(TIER_MILESTONES[i]["size"])
		var base_label: String = str(TIER_MILESTONES[i]["label"])
		var pill: PanelContainer = _step_pills[i]
		var lbl: Label = _step_labels[i]
		if tier_size < _current_map_size:
			pill.add_theme_stylebox_override("panel", StorybookUI.make_panel_box(Color("#DDF2E3"), StorybookUI.COL_MINT_DARK, 2, 16, 8.0, 8.0, 0))
			lbl.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK)
			lbl.text = "✓ " + base_label
		elif tier_size == _current_map_size:
			pill.add_theme_stylebox_override("panel", StorybookUI.make_panel_box(Color("#FFE8BC"), StorybookUI.COL_GOLD_DARK, 3, 16, 8.0, 8.0, 2))
			lbl.add_theme_color_override("font_color", StorybookUI.COL_INK)
			lbl.text = "★ " + base_label
		else:
			pill.add_theme_stylebox_override("panel", StorybookUI.make_panel_box(Color("#F3E8D6"), StorybookUI.COL_WOOD_LIGHT, 2, 16, 8.0, 8.0, 0))
			lbl.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
			lbl.text = base_label

	var next_tier: Dictionary = ISO_GROUND_SCRIPT.get_next_expansion_tier(_current_map_size)
	if next_tier.is_empty():
		_next_size = 0
		_next_cost = 0
		_next_required_level = 1
		_upgrade_section.visible = false
		_max_section.visible = true
		var total_cells: int = _current_map_size * _current_map_size
		_max_stats_label.text = "总版图 %d 格 · 可建草坪 %d 格 · 扩建进度 100%%" % [total_cells, current_plots]
		_cancel_btn.visible = false
		_confirm_btn.disabled = false
		_confirm_btn.text = "返回小镇逛逛"
		StorybookUI.style_cta_button(_confirm_btn, "gold", 20)
		return

	_next_size = int(next_tier.get("size", 24))
	_next_cost = int(next_tier.get("cost", 450))
	_next_required_level = int(next_tier.get("required_mayor_level", 3))
	var tier_title: String = str(next_tier.get("title", "扩建小镇"))

	_upgrade_section.visible = true
	_max_section.visible = false
	_cancel_btn.visible = true

	var total_delta: int = _next_size * _next_size - _current_map_size * _current_map_size
	var next_plots: int = ISO_GROUND_SCRIPT.count_buildable_grass(_next_size)
	var plot_delta: int = next_plots - current_plots

	_tier_title_label.text = tier_title
	_plot_summary_label.text = "版图升级：%d×%d ➜ %d×%d（+%d 格总面积 · 新增 +%d 格可建草坪）" % [
		_current_map_size, _current_map_size, _next_size, _next_size, total_delta, plot_delta
	]
	if _next_size == 16:
		_perk_desc_label.text = "在南运河中央架设跨河石板木桥，打通东环新街区与南岸河畔草坪，现有钓鱼码头与全部建筑完好保留！"
	else:
		_perk_desc_label.text = "全面拓展海滨外环草坪与南北石板大道，打造能容纳全套二期名店与萌宠民宅的繁华猫咪都市！"

	var rank_ok: bool = _mayor_level >= _next_required_level
	_rank_req_label.text = "镇长等级要求：Lv.%d（当前 Lv.%d）" % [_next_required_level, _mayor_level]
	if rank_ok:
		_rank_status_label.text = "✓ 已达成"
		_rank_status_label.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK)
	else:
		_rank_status_label.text = "还差 %d 级" % (_next_required_level - _mayor_level)
		_rank_status_label.add_theme_color_override("font_color", StorybookUI.COL_DANGER_DARK)

	var current_coins: int = EconomyManager.coins if is_instance_valid(EconomyManager) else 0
	var coins_ok: bool = current_coins >= _next_cost
	_cost_req_label.text = "扩建费用：%d 小鱼干（现有 %d）" % [_next_cost, current_coins]
	if coins_ok:
		_cost_status_label.text = "✓ 资金充足"
		_cost_status_label.add_theme_color_override("font_color", StorybookUI.COL_MINT_DARK)
	else:
		_cost_status_label.text = "还差 %d" % (_next_cost - current_coins)
		_cost_status_label.add_theme_color_override("font_color", StorybookUI.COL_DANGER_DARK)

	var can_expand: bool = rank_ok and coins_ok
	_confirm_btn.text = "确认扩建土地"
	_confirm_btn.disabled = not can_expand
	StorybookUI.style_cta_button(_confirm_btn, "mint" if can_expand else "coral", 20)

	if can_expand:
		_hint_label.visible = false
	elif not rank_ok:
		_hint_label.visible = true
		_hint_label.text = "完成每日委托或提升小镇繁荣度，达到镇长 Lv.%d 即可解锁本次扩建~" % _next_required_level
	else:
		_hint_label.visible = true
		_hint_label.text = "再营业赚取 %d 小鱼干就能立刻动工扩建小镇啦~" % (_next_cost - current_coins)


func _on_confirm_pressed() -> void:
	if _closing:
		return
	if _next_size <= 0:
		_close_popup()
		return
	if _mayor_level < _next_required_level:
		return
	if is_instance_valid(EconomyManager) and EconomyManager.coins < _next_cost:
		return
	if is_instance_valid(AudioManager):
		AudioManager.play_sfx("coin_earn", -1.0, 0.04)
	expand_confirmed.emit(_next_size, _next_cost)
	_close_popup()


func _on_backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_close_popup()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_close_popup()


func _close_popup() -> void:
	if _closing:
		return
	_closing = true
	closed.emit()
	queue_free()
