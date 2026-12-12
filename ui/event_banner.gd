class_name EventBanner
extends PanelContainer

## 限时小镇节庆 / VIP 探店 / 雨天奇遇浮动横幅（高度 ~56px，贴合 StatusStrip 下方不遮挡主城）
## 自动订阅 EventManager.event_started 与 event_ended，无活跃事件时自动隐藏。

signal vip_focus_requested(shop_id: String)

var _icon_pill: PanelContainer
var _icon_label: Label
var _title_label: Label
var _timer_pill: PanelContainer
var _timer_label: Label
var _vip_btn: Button

var _current_event_id: String = ""
var _active_vip_shop_id: String = ""
var _pulse_time: float = 0.0
var _pop_tween: Tween


func _get_autoload(autoload_name: String) -> Node:
	if not is_inside_tree():
		return null
	return get_tree().root.get_node_or_null(autoload_name)


func _ready() -> void:
	custom_minimum_size = Vector2(0.0, 62.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	_connect_signals()
	refresh_view()


func _exit_tree() -> void:
	if _pop_tween != null and _pop_tween.is_running():
		_pop_tween.kill()
	_pop_tween = null
	var em: Node = _get_autoload("EventManager")
	if em != null:
		if em.is_connected("event_started", _on_event_started):
			em.disconnect("event_started", _on_event_started)
		if em.is_connected("event_ended", _on_event_ended):
			em.disconnect("event_ended", _on_event_ended)


func _process(delta: float) -> void:
	if not visible:
		return
	_pulse_time += delta
	var em: Node = _get_autoload("EventManager")
	if em == null:
		return
	if not bool(em.call("is_event_active")):
		_hide_banner()
		return
	var ev: Dictionary = em.call("get_active_event") as Dictionary
	var rem_sec: float = float(ev.get("remaining_sec", 0.0))
	if _timer_label != null:
		_timer_label.text = format_countdown(rem_sec)
	if _current_event_id == "seafood_festival" or _current_event_id == "vip_visit":
		queue_redraw()


func _draw() -> void:
	if not visible or size.x < 40.0:
		return
	# 海滨鱼干节顶部点缀暖绘本小彩旗，营造轻快节庆氛围
	if _current_event_id == "seafood_festival":
		var flag_colors: Array[Color] = [
			StorybookUI.COL_CORAL,
			StorybookUI.COL_GOLD,
			StorybookUI.COL_MINT,
			Color("#F59A70"),
		]
		var spacing: float = 28.0
		var start_x: float = 22.0
		var end_x: float = size.x - 22.0
		var idx: int = 0
		var x: float = start_x
		while x + 14.0 < end_x:
			var sway: float = sin(_pulse_time * 3.0 + float(idx) * 0.7) * 1.4
			var tri := PackedVector2Array([
				Vector2(x, 3.0),
				Vector2(x + 12.0, 3.0),
				Vector2(x + 6.0 + sway, 11.0),
			])
			draw_colored_polygon(tri, Color(flag_colors[idx % flag_colors.size()], 0.85))
			x += spacing
			idx += 1


func _connect_signals() -> void:
	var em: Node = _get_autoload("EventManager")
	if em == null:
		return
	if not em.is_connected("event_started", _on_event_started):
		em.connect("event_started", _on_event_started)
	if not em.is_connected("event_ended", _on_event_ended):
		em.connect("event_ended", _on_event_ended)


func _build_ui() -> void:
	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_PASS
	hbox.add_theme_constant_override("separation", 10)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(hbox)

	_icon_pill = PanelContainer.new()
	_icon_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_pill.custom_minimum_size = Vector2(36.0, 32.0)
	hbox.add_child(_icon_pill)

	_icon_label = Label.new()
	_icon_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_icon_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_icon_label.add_theme_font_size_override("font_size", 18)
	_icon_pill.add_child(_icon_label)

	_title_label = Label.new()
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title_label.clip_text = true
	_title_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_title_label.add_theme_font_size_override("font_size", 21)
	hbox.add_child(_title_label)

	_timer_pill = PanelContainer.new()
	_timer_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(_timer_pill)

	_timer_label = Label.new()
	_timer_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
	_timer_label.add_theme_font_size_override("font_size", 20)
	_timer_label.text = "00:00"
	_timer_pill.add_child(_timer_label)

	_vip_btn = Button.new()
	_vip_btn.text = "前往探店"
	_vip_btn.custom_minimum_size = Vector2(128.0, 54.0)
	_vip_btn.add_theme_font_size_override("font_size", 20)
	_vip_btn.visible = false
	_vip_btn.pressed.connect(_on_vip_button_pressed)
	StorybookUI.style_cta_button(_vip_btn, "gold", 12)
	hbox.add_child(_vip_btn)


## 刷新横幅状态、主题配色与倒计时（支持手动调用或响应事件信号）
func refresh_view() -> void:
	var em: Node = _get_autoload("EventManager")
	if em == null or not bool(em.call("is_event_active")):
		_hide_banner()
		return
	var ev: Dictionary = em.call("get_active_event") as Dictionary
	_apply_event_data(ev, false)


static func format_countdown(seconds: float) -> String:
	var total_sec: int = int(ceil(maxf(0.0, seconds)))
	var mins: int = total_sec / 60
	var secs: int = total_sec % 60
	return "%02d:%02d" % [mins, secs]


func _on_event_started(event_data: Dictionary) -> void:
	_apply_event_data(event_data, true)


func _on_event_ended(_event_id: String) -> void:
	var em: Node = _get_autoload("EventManager")
	if em != null and bool(em.call("is_event_active")):
		_apply_event_data(em.call("get_active_event") as Dictionary, false)
	else:
		_hide_banner()


func _apply_event_data(event_data: Dictionary, animate_pop: bool) -> void:
	if event_data.is_empty():
		_hide_banner()
		return
	var event_id: String = str(event_data.get("id", ""))
	if event_id.is_empty():
		_hide_banner()
		return

	_current_event_id = event_id
	_active_vip_shop_id = str(event_data.get("target_shop_id", ""))
	visible = true

	var title_txt: String = str(event_data.get("title", ""))
	var cd_txt: String = format_countdown(float(event_data.get("remaining_sec", 0.0)))
	if _title_label != null:
		_title_label.text = title_txt
	if _timer_label != null:
		_timer_label.text = cd_txt
	tooltip_text = "%s（剩余 %s）" % [title_txt, cd_txt]

	_apply_theme_for_event(event_id)

	if _vip_btn != null:
		_vip_btn.visible = event_id == "vip_visit" and not _active_vip_shop_id.is_empty()

	if animate_pop and is_inside_tree() and DisplayServer.get_name() != "headless":
		_play_pop_animation()
	queue_redraw()


func _apply_theme_for_event(event_id: String) -> void:
	match event_id:
		"seafood_festival":
			add_theme_stylebox_override(
				"panel",
				StorybookUI.make_panel_box(Color("#FFECD2", 0.97), StorybookUI.COL_CORAL_DARK, 3, 18, 12.0, 4.0, 4)
			)
			if _icon_pill != null:
				_icon_pill.add_theme_stylebox_override(
					"panel",
					StorybookUI.make_panel_box(StorybookUI.COL_CORAL_BTN, StorybookUI.COL_INK, 2, 11, 6.0, 2.0, 0)
				)
			if _icon_label != null:
				_icon_label.text = "🎏"
				_icon_label.add_theme_color_override("font_color", StorybookUI.COL_BTN_TEXT_LIGHT)
			if _title_label != null:
				_title_label.add_theme_color_override("font_color", Color("#8C3216"))
			if _timer_pill != null:
				_timer_pill.add_theme_stylebox_override(
					"panel",
					StorybookUI.make_panel_box(Color("#FFF7E6", 0.95), StorybookUI.COL_CORAL_DARK, 2, 10, 8.0, 2.0, 0)
				)
			if _timer_label != null:
				_timer_label.add_theme_color_override("font_color", Color("#8C3216"))

		"vip_visit":
			add_theme_stylebox_override(
				"panel",
				StorybookUI.make_panel_box(Color("#FFF4CE", 0.98), StorybookUI.COL_GOLD_DARK, 3, 18, 12.0, 4.0, 4)
			)
			if _icon_pill != null:
				_icon_pill.add_theme_stylebox_override(
					"panel",
					StorybookUI.make_panel_box(StorybookUI.COL_GOLD, StorybookUI.COL_INK, 2, 11, 6.0, 2.0, 0)
				)
			if _icon_label != null:
				_icon_label.text = "⭐"
				_icon_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
			if _title_label != null:
				_title_label.add_theme_color_override("font_color", Color("#6A3E05"))
			if _timer_pill != null:
				_timer_pill.add_theme_stylebox_override(
					"panel",
					StorybookUI.make_panel_box(Color("#FFF9E6", 0.96), StorybookUI.COL_GOLD_DARK, 2, 10, 8.0, 2.0, 0)
				)
			if _timer_label != null:
				_timer_label.add_theme_color_override("font_color", Color("#6A3E05"))
			if _vip_btn != null:
				StorybookUI.style_cta_button(_vip_btn, "gold", 12)

		"rainy_rare_stray":
			add_theme_stylebox_override(
				"panel",
				StorybookUI.make_panel_box(Color("#E6F4FC", 0.97), Color("#326A91"), 3, 18, 12.0, 4.0, 4)
			)
			if _icon_pill != null:
				_icon_pill.add_theme_stylebox_override(
					"panel",
					StorybookUI.make_panel_box(Color("#326A91"), Color("#1E4663"), 2, 11, 6.0, 2.0, 0)
				)
			if _icon_label != null:
				_icon_label.text = "🌧"
				_icon_label.add_theme_color_override("font_color", StorybookUI.COL_BTN_TEXT_LIGHT)
			if _title_label != null:
				_title_label.add_theme_color_override("font_color", Color("#1E4663"))
			if _timer_pill != null:
				_timer_pill.add_theme_stylebox_override(
					"panel",
					StorybookUI.make_panel_box(Color("#F4FAFE", 0.96), Color("#326A91"), 2, 10, 8.0, 2.0, 0)
				)
			if _timer_label != null:
				_timer_label.add_theme_color_override("font_color", Color("#1E4663"))

		_:
			add_theme_stylebox_override(
				"panel",
				StorybookUI.make_panel_box(StorybookUI.COL_CREAM, StorybookUI.COL_INK, 2, 18, 12.0, 4.0, 3)
			)
			if _icon_pill != null:
				_icon_pill.add_theme_stylebox_override(
					"panel",
					StorybookUI.make_panel_box(StorybookUI.COL_GOLD, StorybookUI.COL_INK, 2, 11, 6.0, 2.0, 0)
				)
			if _icon_label != null:
				_icon_label.text = "✨"
				_icon_label.add_theme_color_override("font_color", StorybookUI.COL_INK)
			if _title_label != null:
				_title_label.add_theme_color_override("font_color", StorybookUI.COL_INK)


func _hide_banner() -> void:
	_current_event_id = ""
	_active_vip_shop_id = ""
	visible = false
	if _vip_btn != null:
		_vip_btn.visible = false


func _play_pop_animation() -> void:
	if _pop_tween != null and _pop_tween.is_running():
		_pop_tween.kill()
	pivot_offset = size * 0.5
	scale = Vector2(0.96, 0.94)
	_pop_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_pop_tween.tween_property(self, "scale", Vector2.ONE, 0.22)


func _on_vip_button_pressed() -> void:
	if _active_vip_shop_id.is_empty():
		return
	var audio: Node = _get_autoload("AudioManager")
	if audio != null:
		audio.call("play_sfx", "ui_click")
	vip_focus_requested.emit(_active_vip_shop_id)
