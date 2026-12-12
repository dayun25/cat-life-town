class_name GoalTrackerStrip
extends PanelContainer

## 主城顶部紧凑浮动目标条（高度 ~56px）
## 实时展示当前主线里程碑进度，或当里程碑/每日委托/宝箱可领奖时高亮提醒；点击后发出 open_board_requested 信号。

signal open_board_requested()

var _rank_label: Label
var _goal_label: Label
var _action_btn: Button
var _prev_claimable_total: int = 0
var _pop_tween: Tween


func _get_autoload(autoload_name: String) -> Node:
	if not is_inside_tree():
		return null
	return get_tree().root.get_node_or_null(autoload_name)


func _ready() -> void:
	custom_minimum_size = Vector2(0.0, 62.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_build_ui()
	_connect_signals()
	refresh_view()


func _exit_tree() -> void:
	if _pop_tween != null and _pop_tween.is_running():
		_pop_tween.kill()
	_pop_tween = null
	var qm: Node = _get_autoload("QuestManager")
	if qm != null:
		if qm.is_connected("quests_updated", refresh_view):
			qm.disconnect("quests_updated", refresh_view)
		if qm.is_connected("mayor_rank_changed", _on_mayor_rank_changed):
			qm.disconnect("mayor_rank_changed", _on_mayor_rank_changed)


func _connect_signals() -> void:
	var qm: Node = _get_autoload("QuestManager")
	if qm != null:
		if not qm.is_connected("quests_updated", refresh_view):
			qm.connect("quests_updated", refresh_view)
		if not qm.is_connected("mayor_rank_changed", _on_mayor_rank_changed):
			qm.connect("mayor_rank_changed", _on_mayor_rank_changed)


func _on_mayor_rank_changed(_new_level: int, _title: String) -> void:
	refresh_view()


func _build_ui() -> void:
	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_PASS
	hbox.add_theme_constant_override("separation", 10)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(hbox)

	var rank_pill := PanelContainer.new()
	rank_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rank_pill.add_theme_stylebox_override(
		"panel",
		StorybookUI.make_panel_box(StorybookUI.COL_GOLD, StorybookUI.COL_INK, 2, 11, 8.0, 2.0, 0)
	)
	hbox.add_child(rank_pill)

	_rank_label = Label.new()
	_rank_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rank_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_rank_label.add_theme_font_size_override("font_size", 20)
	rank_pill.add_child(_rank_label)

	_goal_label = Label.new()
	_goal_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_goal_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_goal_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_goal_label.clip_text = true
	_goal_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_goal_label.add_theme_font_size_override("font_size", 22)
	hbox.add_child(_goal_label)

	_action_btn = Button.new()
	_action_btn.custom_minimum_size = Vector2(118.0, 54.0)
	_action_btn.add_theme_font_size_override("font_size", 21)
	_action_btn.pressed.connect(_on_trigger_open)
	hbox.add_child(_action_btn)


func refresh_view() -> void:
	if _rank_label == null or _goal_label == null or _action_btn == null:
		return
	var qm: Node = _get_autoload("QuestManager")
	if qm == null:
		return

	var rank_info: Dictionary = qm.call("get_mayor_rank_info") as Dictionary
	var lv: int = int(rank_info.get("level", 1))
	_rank_label.text = "Lv.%d" % lv

	var claimable_total: int = int(qm.call("get_claimable_count"))
	var ms: Dictionary = qm.call("get_current_milestone") as Dictionary

	if claimable_total > 0:
		add_theme_stylebox_override(
			"panel",
			StorybookUI.make_panel_box(Color("#FFF0D4", 0.98), StorybookUI.COL_CORAL_DARK, 3, 18, 12.0, 4.0, 4)
		)
		if bool(qm.call("can_claim_current_milestone")) and not ms.is_empty():
			_goal_label.text = "🎁 可领奖！%s (+%d小鱼干)" % [str(ms.get("title", "")), int(ms.get("reward_coins", 0))]
		else:
			_goal_label.text = "🎁 可领奖！委托板有 %d 项奖励待领取" % claimable_total
		_goal_label.add_theme_color_override("font_color", StorybookUI.COL_CORAL_DARK)
		_action_btn.text = "领奖"
		StorybookUI.style_cta_button(_action_btn, "coral", 12)
		tooltip_text = "%s\n点击打开委托板领奖" % _goal_label.text
		if claimable_total > _prev_claimable_total and is_inside_tree() and DisplayServer.get_name() != "headless":
			_play_claimable_pop()
	else:
		add_theme_stylebox_override(
			"panel",
			StorybookUI.make_panel_box(Color("#FFF8EC", 0.94), StorybookUI.COL_INK, 2, 18, 12.0, 4.0, 3)
		)
		_goal_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
		if not ms.is_empty():
			var ms_title: String = str(ms.get("title", ""))
			var ms_prog: int = int(ms.get("progress", 0))
			var ms_target: int = int(ms.get("target", 1))
			var ms_hint: String = str(ms.get("hint", ""))
			_goal_label.text = "🎯 %s (%d/%d)" % [ms_title, ms_prog, ms_target]
			tooltip_text = "当前主线：%s (%d/%d)\n%s" % [ms_title, ms_prog, ms_target, ms_hint]
		else:
			var claimed_daily: int = int(qm.call("get_claimed_daily_count"))
			if claimed_daily < 3:
				_goal_label.text = "📋 每日委托进度 (%d/3)" % claimed_daily
			else:
				_goal_label.text = "🏆 镇长 Lv.%d · 今日委托已全部完成" % lv
			tooltip_text = "%s\n点击打开委托板" % _goal_label.text
		_action_btn.text = "委托 ›"
		StorybookUI.style_cta_button(_action_btn, "cream", 12)

	_prev_claimable_total = claimable_total


func _play_claimable_pop() -> void:
	if _pop_tween != null and _pop_tween.is_running():
		_pop_tween.kill()
	pivot_offset = size * 0.5
	scale = Vector2(0.97, 0.95)
	_pop_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_pop_tween.tween_property(self, "scale", Vector2.ONE, 0.22)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_on_trigger_open()
			accept_event()


func _on_trigger_open() -> void:
	var audio: Node = _get_autoload("AudioManager")
	if audio != null:
		audio.call("play_sfx", "ui_click")
	open_board_requested.emit()
