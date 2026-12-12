class_name QuestBoardPanel
extends Control

## 镇长成长等级、主线里程碑与每日 3 单委托板弹窗（竖屏 1080×1920 暖绘本风格）

signal closed()

var _mayor_badge_label: Label
var _mayor_fame_label: Label
var _mayor_progress_bar: ProgressBar
var _mayor_next_label: Label

var _milestone_card: PanelContainer
var _milestone_step_label: Label
var _milestone_reward_label: Label
var _milestone_title_label: Label
var _milestone_progress_bar: ProgressBar
var _milestone_progress_label: Label
var _milestone_hint_label: Label
var _milestone_claim_btn: Button

var _daily_header_label: Label
var _daily_count_label: Label
var _orders_vbox: VBoxContainer

var _chest_card: PanelContainer
var _chest_title_label: Label
var _chest_desc_label: Label
var _chest_progress_bar: ProgressBar
var _chest_btn: Button

var _scroll: ScrollContainer
var _closing: bool = false


func _get_autoload(autoload_name: String) -> Node:
	if not is_inside_tree():
		return null
	return get_tree().root.get_node_or_null(autoload_name)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_connect_signals()
	refresh_content()
	if DisplayServer.get_name() != "headless":
		modulate.a = 0.0
		var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tw.tween_property(self, "modulate:a", 1.0, 0.14)


func _exit_tree() -> void:
	var qm: Node = _get_autoload("QuestManager")
	if qm != null:
		if qm.is_connected("quests_updated", refresh_content):
			qm.disconnect("quests_updated", refresh_content)
		if qm.is_connected("mayor_rank_changed", _on_mayor_rank_changed):
			qm.disconnect("mayor_rank_changed", _on_mayor_rank_changed)
	var eco: Node = _get_autoload("EconomyManager")
	if eco != null:
		if eco.is_connected("resources_changed", _on_resources_changed):
			eco.disconnect("resources_changed", _on_resources_changed)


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
	var qm: Node = _get_autoload("QuestManager")
	if qm != null:
		if not qm.is_connected("quests_updated", refresh_content):
			qm.connect("quests_updated", refresh_content)
		if not qm.is_connected("mayor_rank_changed", _on_mayor_rank_changed):
			qm.connect("mayor_rank_changed", _on_mayor_rank_changed)
	var eco: Node = _get_autoload("EconomyManager")
	if eco != null:
		if not eco.is_connected("resources_changed", _on_resources_changed):
			eco.connect("resources_changed", _on_resources_changed)


func _on_mayor_rank_changed(_new_level: int, _title: String) -> void:
	if not _closing:
		refresh_content()


func _on_resources_changed(_coins: int, _fish: int, _fame: int) -> void:
	if not _closing:
		refresh_content()


func _make_progress_bar(fill_color: Color, height: float = 24.0) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0.0, height)
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("#E7D6BC")
	bg.border_color = StorybookUI.COL_INK
	bg.set_border_width_all(2)
	bg.set_corner_radius_all(12)

	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.border_color = StorybookUI.COL_INK
	fill.set_border_width_all(2)
	fill.set_corner_radius_all(10)

	pb.add_theme_stylebox_override("background", bg)
	pb.add_theme_stylebox_override("fill", fill)
	return pb


func _make_pill_label(text_str: String, bg_color: Color, text_color: Color, font_size: int = 18) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(bg_color, StorybookUI.COL_INK, 2, 12, 10.0, 4.0, 0)
	)
	var lbl := Label.new()
	lbl.text = text_str
	lbl.add_theme_color_override("font_color", text_color)
	lbl.add_theme_font_size_override("font_size", font_size)
	pill.add_child(lbl)
	return pill


func _build_ui() -> void:
	# 半透明暖棕遮罩背景（点击空白处关闭，拦截穿透）
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color("#3A2719", 0.58)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(_on_backdrop_input)
	add_child(backdrop)

	# 居中竖屏主体弹窗容器（安全区 + 960px 限宽）
	var margin := MarginContainer.new()
	margin.name = "SafeMargin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(margin)
	SafeAreaHelper.apply_to_control(margin, 24.0, 72.0, -24.0, -72.0, 960.0)

	var card := PanelContainer.new()
	card.name = "QuestBoardCard"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_CREAM, StorybookUI.COL_INK, 4, 26, 20.0, 18.0, 8)
	)
	margin.add_child(card)

	var root_vbox := VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override("separation", 14)
	card.add_child(root_vbox)

	# 顶部标题栏
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	root_vbox.add_child(header)

	var title_vbox := VBoxContainer.new()
	title_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vbox.add_theme_constant_override("separation", 2)
	header.add_child(title_vbox)

	var title_lbl := Label.new()
	title_lbl.text = "镇长成长 & 每日委托板"
	title_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK)
	title_lbl.add_theme_font_size_override("font_size", 36)
	title_vbox.add_child(title_lbl)

	var sub_lbl := Label.new()
	sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_lbl.text = "完成主线里程碑与每日委托，赢取小鱼干与繁荣度"
	sub_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	sub_lbl.add_theme_font_size_override("font_size", 22)
	title_vbox.add_child(sub_lbl)

	var close_btn := Button.new()
	close_btn.name = "CloseButton"
	close_btn.text = "关闭"
	close_btn.custom_minimum_size = Vector2(132.0, 76.0)
	close_btn.add_theme_font_size_override("font_size", 26)
	StorybookUI.style_cta_button(close_btn, "wood", 16)
	close_btn.pressed.connect(_close_panel)
	header.add_child(close_btn)

	# 纵向滚动内容区
	_scroll = ScrollContainer.new()
	_scroll.name = "QuestScroll"
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vbox.add_child(_scroll)

	var content_vbox := VBoxContainer.new()
	content_vbox.name = "QuestContentVBox"
	content_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_vbox.add_theme_constant_override("separation", 16)
	_scroll.add_child(content_vbox)

	# 1. 顶部卡片：镇长成长徽章
	_build_mayor_rank_card(content_vbox)

	# 2. 中部卡片：当前主线里程碑
	_build_milestone_card(content_vbox)

	# 3. 底部区域：每日 3 单委托 + 每日全勤宝箱
	_build_daily_section(content_vbox)


func _build_mayor_rank_card(parent: Control) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#FFF1D4"), StorybookUI.COL_INK, 3, 20, 18.0, 14.0, 4)
	)
	parent.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	card.add_child(vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(top_row)

	var star_tex := StorybookUI.load_icon("res://assets/textures/ui/icon_fame_star.png", 38)
	if star_tex != null:
		var icon_rect := TextureRect.new()
		icon_rect.texture = star_tex
		icon_rect.custom_minimum_size = Vector2(38.0, 38.0)
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		top_row.add_child(icon_rect)

	_mayor_badge_label = Label.new()
	_mayor_badge_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mayor_badge_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mayor_badge_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_mayor_badge_label.add_theme_font_size_override("font_size", 30)
	top_row.add_child(_mayor_badge_label)

	var fame_pill := PanelContainer.new()
	fame_pill.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_GOLD, StorybookUI.COL_INK, 2, 14, 12.0, 5.0, 0)
	)
	top_row.add_child(fame_pill)

	_mayor_fame_label = Label.new()
	_mayor_fame_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_mayor_fame_label.add_theme_font_size_override("font_size", 22)
	fame_pill.add_child(_mayor_fame_label)

	_mayor_progress_bar = _make_progress_bar(StorybookUI.COL_GOLD, 26.0)
	vbox.add_child(_mayor_progress_bar)

	_mayor_next_label = Label.new()
	_mayor_next_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mayor_next_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_mayor_next_label.add_theme_font_size_override("font_size", 22)
	vbox.add_child(_mayor_next_label)


func _build_milestone_card(parent: Control) -> void:
	_milestone_card = PanelContainer.new()
	_milestone_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_milestone_card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#FFFDF7"), StorybookUI.COL_CORAL_DARK, 3, 20, 18.0, 14.0, 4)
	)
	parent.add_child(_milestone_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_milestone_card.add_child(vbox)

	var tag_row := HFlowContainer.new()
	tag_row.add_theme_constant_override("h_separation", 10)
	tag_row.add_theme_constant_override("v_separation", 6)
	vbox.add_child(tag_row)

	var step_pill := PanelContainer.new()
	step_pill.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_CORAL_BTN, StorybookUI.COL_INK, 2, 12, 10.0, 4.0, 0)
	)
	tag_row.add_child(step_pill)

	_milestone_step_label = Label.new()
	_milestone_step_label.add_theme_color_override("font_color", StorybookUI.COL_BTN_TEXT_LIGHT)
	_milestone_step_label.add_theme_font_size_override("font_size", 22)
	step_pill.add_child(_milestone_step_label)

	_milestone_reward_label = Label.new()
	_milestone_reward_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_milestone_reward_label.add_theme_color_override("font_color", StorybookUI.COL_CORAL_DARK)
	_milestone_reward_label.add_theme_font_size_override("font_size", 23)
	tag_row.add_child(_milestone_reward_label)

	_milestone_title_label = Label.new()
	_milestone_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_milestone_title_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_milestone_title_label.add_theme_font_size_override("font_size", 28)
	vbox.add_child(_milestone_title_label)

	var prog_row := HBoxContainer.new()
	prog_row.add_theme_constant_override("separation", 12)
	vbox.add_child(prog_row)

	_milestone_progress_bar = _make_progress_bar(StorybookUI.COL_MINT, 26.0)
	prog_row.add_child(_milestone_progress_bar)

	_milestone_progress_label = Label.new()
	_milestone_progress_label.custom_minimum_size = Vector2(104.0, 0.0)
	_milestone_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_milestone_progress_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_milestone_progress_label.add_theme_font_size_override("font_size", 23)
	prog_row.add_child(_milestone_progress_label)

	var footer_row := HBoxContainer.new()
	footer_row.add_theme_constant_override("separation", 12)
	footer_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(footer_row)

	_milestone_hint_label = Label.new()
	_milestone_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_milestone_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_milestone_hint_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_milestone_hint_label.add_theme_font_size_override("font_size", 22)
	footer_row.add_child(_milestone_hint_label)

	_milestone_claim_btn = Button.new()
	_milestone_claim_btn.name = "MilestoneClaimButton"
	_milestone_claim_btn.custom_minimum_size = Vector2(184.0, 78.0)
	_milestone_claim_btn.add_theme_font_size_override("font_size", 25)
	_milestone_claim_btn.text = "领取奖励"
	StorybookUI.style_cta_button(_milestone_claim_btn, "coral", 16)
	_milestone_claim_btn.pressed.connect(_on_claim_milestone_pressed)
	footer_row.add_child(_milestone_claim_btn)


func _build_daily_section(parent: Control) -> void:
	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 10)
	parent.add_child(header_row)

	_daily_header_label = Label.new()
	_daily_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_daily_header_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_daily_header_label.add_theme_font_size_override("font_size", 28)
	header_row.add_child(_daily_header_label)

	_daily_count_label = Label.new()
	_daily_count_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_daily_count_label.add_theme_font_size_override("font_size", 22)
	header_row.add_child(_daily_count_label)

	_orders_vbox = VBoxContainer.new()
	_orders_vbox.name = "DailyOrdersVBox"
	_orders_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_orders_vbox.add_theme_constant_override("separation", 12)
	parent.add_child(_orders_vbox)

	# 每日全勤宝箱卡片
	_chest_card = PanelContainer.new()
	_chest_card.name = "BonusChestCard"
	_chest_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chest_card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(Color("#FCEBC8"), StorybookUI.COL_GOLD_DARK, 3, 20, 16.0, 14.0, 4)
	)
	parent.add_child(_chest_card)

	var chest_hbox := HBoxContainer.new()
	chest_hbox.add_theme_constant_override("separation", 12)
	_chest_card.add_child(chest_hbox)

	var chest_info := VBoxContainer.new()
	chest_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chest_info.add_theme_constant_override("separation", 8)
	chest_hbox.add_child(chest_info)

	_chest_title_label = Label.new()
	_chest_title_label.text = "🎁 每日满单全勤宝箱"
	_chest_title_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_chest_title_label.add_theme_font_size_override("font_size", 27)
	chest_info.add_child(_chest_title_label)

	var chest_coins: int = 200
	var chest_fame: int = 30
	var qm: Node = _get_autoload("QuestManager")
	if qm != null:
		chest_coins = int(qm.get("DAILY_CHEST_REWARD_COINS"))
		chest_fame = int(qm.get("DAILY_CHEST_REWARD_FAME"))

	_chest_desc_label = Label.new()
	_chest_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chest_desc_label.text = "领取全部 3 单每日委托即可开启（+%d 小鱼干 · +%d 繁荣度）" % [
		chest_coins,
		chest_fame,
	]
	_chest_desc_label.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	_chest_desc_label.add_theme_font_size_override("font_size", 22)
	chest_info.add_child(_chest_desc_label)

	_chest_progress_bar = _make_progress_bar(StorybookUI.COL_GOLD, 22.0)
	_chest_progress_bar.max_value = 3.0
	chest_info.add_child(_chest_progress_bar)

	_chest_btn = Button.new()
	_chest_btn.name = "BonusChestButton"
	_chest_btn.custom_minimum_size = Vector2(180.0, 78.0)
	_chest_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_chest_btn.add_theme_font_size_override("font_size", 24)
	_chest_btn.pressed.connect(_on_claim_chest_pressed)
	chest_hbox.add_child(_chest_btn)


func refresh_content() -> void:
	if _mayor_badge_label == null or _orders_vbox == null:
		return
	var qm: Node = _get_autoload("QuestManager")
	if qm == null:
		return
	var prev_scroll_y: int = _scroll.scroll_vertical if _scroll != null else 0
	_refresh_mayor_card(qm)
	_refresh_milestone_card(qm)
	_refresh_daily_orders(qm)
	_refresh_bonus_chest(qm)
	if _scroll != null and prev_scroll_y > 0:
		_scroll.set_deferred("scroll_vertical", prev_scroll_y)


func _refresh_mayor_card(qm: Node) -> void:
	var info: Dictionary = qm.call("get_mayor_rank_info") as Dictionary
	var lv: int = int(info.get("level", 1))
	var title: String = str(info.get("title", "初来乍到"))
	var fame_val: int = int(info.get("fame", 0))
	var is_max: bool = bool(info.get("is_max", false))
	var ratio: float = float(info.get("progress_ratio", 0.0))

	_mayor_badge_label.text = "镇长 Lv.%d · %s" % [lv, title]
	_mayor_fame_label.text = "繁荣度 %d" % fame_val
	_mayor_progress_bar.min_value = 0.0
	_mayor_progress_bar.max_value = 100.0
	_mayor_progress_bar.value = ratio * 100.0

	if is_max:
		_mayor_next_label.text = "✨ 已达成最高镇长等级「%s」！猫咪小镇已是远近闻名的奇迹之城~" % title
	else:
		var next_th: int = int(info.get("next_threshold", 30))
		var next_title: String = str(info.get("next_title", ""))
		var remain: int = maxi(0, next_th - fame_val)
		_mayor_next_label.text = "距下一级「Lv.%d · %s」还差 %d 繁荣度（%d / %d）" % [
			lv + 1, next_title, remain, fame_val, next_th
		]


func _refresh_milestone_card(qm: Node) -> void:
	var ms: Dictionary = qm.call("get_current_milestone") as Dictionary
	if ms.is_empty():
		var total_ms: int = 10
		var raw_ms_list: Variant = qm.get("MAIN_MILESTONES")
		if typeof(raw_ms_list) == TYPE_ARRAY and not (raw_ms_list as Array).is_empty():
			total_ms = (raw_ms_list as Array).size()
		_milestone_card.add_theme_stylebox_override(
			"panel",
			StorybookUI.make_panel_box(Color("#EAF7EE"), StorybookUI.COL_MINT_DARK, 3, 20, 18.0, 14.0, 4)
		)
		_milestone_step_label.text = "主线里程碑 %d / %d" % [total_ms, total_ms]
		_milestone_reward_label.text = "全部达成"
		_milestone_title_label.text = "🏆 恭喜！全部 %d 项镇长主线里程碑已达成！" % total_ms
		_milestone_progress_bar.max_value = 1.0
		_milestone_progress_bar.value = 1.0
		_milestone_progress_label.text = "%d / %d" % [total_ms, total_ms]
		_milestone_hint_label.text = "每天回来完成每日委托，继续扩建你的治愈猫咪大都市吧~"
		_milestone_claim_btn.text = "已全部领奖"
		_milestone_claim_btn.disabled = true
		StorybookUI.style_badge_button(_milestone_claim_btn, Color("#DCF2E4"), StorybookUI.COL_MINT_DARK, StorybookUI.COL_MINT_DARK, 16)
		return

	var step: int = int(ms.get("step", 1))
	var total_steps: int = int(ms.get("total_steps", 10))
	var progress: int = int(ms.get("progress", 0))
	var target: int = maxi(1, int(ms.get("target", 1)))
	var completed: bool = bool(ms.get("completed", false))

	_milestone_step_label.text = "主线里程碑 %d / %d" % [step, total_steps]
	_milestone_reward_label.text = "+%d 小鱼干 · +%d 繁荣度" % [
		int(ms.get("reward_coins", 0)),
		int(ms.get("reward_fame", 0)),
	]
	_milestone_title_label.text = "🎯 %s" % str(ms.get("title", ""))
	_milestone_progress_bar.min_value = 0.0
	_milestone_progress_bar.max_value = float(target)
	_milestone_progress_bar.value = float(progress)
	_milestone_progress_label.text = "%d / %d" % [progress, target]
	_milestone_hint_label.text = str(ms.get("hint", ""))

	if completed:
		_milestone_card.add_theme_stylebox_override(
			"panel",
			StorybookUI.make_panel_box(Color("#FFF5E2"), StorybookUI.COL_CORAL_DARK, 3, 20, 18.0, 14.0, 5)
		)
		_milestone_claim_btn.text = "领取奖励"
		_milestone_claim_btn.disabled = false
		StorybookUI.style_cta_button(_milestone_claim_btn, "coral", 16)
	else:
		_milestone_card.add_theme_stylebox_override(
			"panel",
			StorybookUI.make_panel_box(Color("#FFFDF7"), StorybookUI.COL_WOOD, 3, 20, 18.0, 14.0, 4)
		)
		_milestone_claim_btn.text = "进行中"
		_milestone_claim_btn.disabled = true
		StorybookUI.style_cta_button(_milestone_claim_btn, "cream", 16)


func _refresh_daily_orders(qm: Node) -> void:
	var day_num: int = int(qm.get("current_day"))
	var claimed_count: int = int(qm.call("get_claimed_daily_count"))
	_daily_header_label.text = "📋 每日委托（第 %d 天）" % day_num
	_daily_count_label.text = "已领 %d / 3 单" % claimed_count

	for child in _orders_vbox.get_children():
		child.queue_free()

	var orders_var: Variant = qm.call("get_daily_orders")
	if typeof(orders_var) == TYPE_ARRAY:
		for raw_order in orders_var as Array:
			if typeof(raw_order) == TYPE_DICTIONARY:
				_orders_vbox.add_child(_build_daily_order_card(raw_order as Dictionary))


func _build_daily_order_card(order: Dictionary) -> Control:
	var idx: int = int(order.get("index", 0))
	var progress: int = int(order.get("progress", 0))
	var target: int = maxi(1, int(order.get("target", 1)))
	var completed: bool = bool(order.get("completed", false))
	var claimed: bool = bool(order.get("claimed", false))

	var bg_col: Color = Color("#FFFDF8")
	var bd_col: Color = StorybookUI.COL_WOOD_LIGHT
	if claimed:
		bg_col = Color("#EEF5EE")
		bd_col = StorybookUI.COL_MINT_DARK
	elif completed:
		bg_col = Color("#FFF4DE")
		bd_col = StorybookUI.COL_CORAL_DARK

	var card := PanelContainer.new()
	card.name = "DailyOrderCard_%d" % idx
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(bg_col, bd_col, 2, 18, 14.0, 12.0, 2)
	)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	card.add_child(hbox)

	var left_vbox := VBoxContainer.new()
	left_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vbox.add_theme_constant_override("separation", 8)
	hbox.add_child(left_vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	left_vbox.add_child(top_row)

	var tag_bg: Color = Color("#F5DFC0") if not claimed else Color("#D2ECD9")
	var cat_pill: PanelContainer = _make_pill_label(str(order.get("category", "委托")), tag_bg, StorybookUI.COL_INK, 22)
	cat_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	top_row.add_child(cat_pill)

	var title_lbl := Label.new()
	title_lbl.name = "OrderTitleLabel"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_lbl.text = str(order.get("title", ""))
	title_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK if not claimed else StorybookUI.COL_INK_SOFT)
	title_lbl.add_theme_font_size_override("font_size", 26)
	top_row.add_child(title_lbl)

	var prog_row := HBoxContainer.new()
	prog_row.add_theme_constant_override("separation", 10)
	left_vbox.add_child(prog_row)

	var pb_col: Color = StorybookUI.COL_MINT if (completed or claimed) else StorybookUI.COL_GOLD
	var pb := _make_progress_bar(pb_col, 22.0)
	pb.min_value = 0.0
	pb.max_value = float(target)
	pb.value = float(progress)
	prog_row.add_child(pb)

	var prog_lbl := Label.new()
	prog_lbl.custom_minimum_size = Vector2(104.0, 0.0)
	prog_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	prog_lbl.text = "%d / %d" % [progress, target]
	prog_lbl.add_theme_color_override("font_color", StorybookUI.COL_INK_SOFT)
	prog_lbl.add_theme_font_size_override("font_size", 22)
	prog_row.add_child(prog_lbl)

	var reward_lbl := Label.new()
	reward_lbl.text = "奖励：+%d 小鱼干 · +%d 繁荣度" % [
		int(order.get("reward_coins", 0)),
		int(order.get("reward_fame", 0)),
	]
	reward_lbl.add_theme_color_override("font_color", StorybookUI.COL_CORAL_DARK if not claimed else StorybookUI.COL_MINT_DARK)
	reward_lbl.add_theme_font_size_override("font_size", 22)
	left_vbox.add_child(reward_lbl)

	var btn := Button.new()
	btn.name = "OrderClaimBtn_%d" % idx
	btn.custom_minimum_size = Vector2(158.0, 76.0)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.add_theme_font_size_override("font_size", 24)
	if claimed:
		btn.text = "已领取 ✓"
		btn.disabled = true
		StorybookUI.style_badge_button(btn, Color("#DCF2E4"), StorybookUI.COL_MINT_DARK, StorybookUI.COL_MINT_DARK, 14)
	elif completed:
		btn.text = "领取"
		btn.disabled = false
		StorybookUI.style_cta_button(btn, "coral", 14)
		btn.pressed.connect(_on_claim_order_pressed.bind(idx))
	else:
		btn.text = "进行中"
		btn.disabled = true
		StorybookUI.style_cta_button(btn, "cream", 14)
	hbox.add_child(btn)

	return card


func _refresh_bonus_chest(qm: Node) -> void:
	var claimed_count: int = int(qm.call("get_claimed_daily_count"))
	var chest_claimed: bool = bool(qm.get("daily_chest_claimed"))
	var can_claim_chest: bool = bool(qm.call("can_claim_daily_bonus_chest"))
	_chest_progress_bar.value = float(claimed_count)

	if chest_claimed:
		_chest_card.add_theme_stylebox_override(
			"panel",
			StorybookUI.make_panel_box(Color("#E8F5EC"), StorybookUI.COL_MINT_DARK, 3, 20, 16.0, 14.0, 3)
		)
		_chest_btn.text = "已开启 ✓"
		_chest_btn.disabled = true
		StorybookUI.style_badge_button(_chest_btn, Color("#DCF2E4"), StorybookUI.COL_MINT_DARK, StorybookUI.COL_MINT_DARK, 16)
	elif can_claim_chest:
		_chest_card.add_theme_stylebox_override(
			"panel",
			StorybookUI.make_panel_box(Color("#FFEAB8"), StorybookUI.COL_CORAL_DARK, 3, 20, 16.0, 14.0, 5)
		)
		_chest_btn.text = "开启宝箱！"
		_chest_btn.disabled = false
		StorybookUI.style_cta_button(_chest_btn, "coral", 16)
	else:
		_chest_card.add_theme_stylebox_override(
			"panel",
			StorybookUI.make_panel_box(Color("#F6E9D2"), StorybookUI.COL_WOOD, 2, 20, 16.0, 14.0, 3)
		)
		_chest_btn.text = "%d / 3 单" % claimed_count
		_chest_btn.disabled = true
		StorybookUI.style_cta_button(_chest_btn, "wood", 16)


func _on_claim_milestone_pressed() -> void:
	var qm: Node = _get_autoload("QuestManager")
	if qm == null:
		return
	var ms: Dictionary = qm.call("get_current_milestone") as Dictionary
	if bool(qm.call("claim_current_milestone")):
		var gm: Node = _get_autoload("GameManager")
		if gm != null:
			gm.call("show_toast", "主线达成！获得 +%d 小鱼干、+%d 繁荣度！" % [
				int(ms.get("reward_coins", 0)),
				int(ms.get("reward_fame", 0)),
			])


func _on_claim_order_pressed(index: int) -> void:
	var qm: Node = _get_autoload("QuestManager")
	if qm == null:
		return
	var orders_var: Variant = qm.call("get_daily_orders")
	if typeof(orders_var) != TYPE_ARRAY:
		return
	var orders: Array = orders_var as Array
	if index < 0 or index >= orders.size():
		return
	var order: Dictionary = orders[index] as Dictionary
	if bool(qm.call("claim_daily_order", index)):
		var gm: Node = _get_autoload("GameManager")
		if gm != null:
			gm.call("show_toast", "委托完成！获得 +%d 小鱼干、+%d 繁荣度！" % [
				int(order.get("reward_coins", 0)),
				int(order.get("reward_fame", 0)),
			])


func _on_claim_chest_pressed() -> void:
	var qm: Node = _get_autoload("QuestManager")
	if qm == null:
		return
	if bool(qm.call("claim_daily_bonus_chest")):
		var gm: Node = _get_autoload("GameManager")
		if gm != null:
			gm.call("show_toast", "每日全勤宝箱已开启！获得 +%d 小鱼干、+%d 繁荣度！" % [
				int(qm.get("DAILY_CHEST_REWARD_COINS")),
				int(qm.get("DAILY_CHEST_REWARD_FAME")),
			])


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
	var audio: Node = _get_autoload("AudioManager")
	if audio != null:
		audio.call("play_sfx", "ui_click")
	closed.emit()
	queue_free()
