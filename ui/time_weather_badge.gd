extends Button

## 紧凑可点击的「昼夜与天气」状态胶囊（如：第1天 · 午后 · ☀晴）
## 悬浮/长按提示当前时段与天气加成；点击打开最新「小镇每日经营日报」（或当日实时速报）。

signal badge_clicked()
signal ledger_opened(panel: Control)

const LEDGER_PANEL_SCRIPT := preload("res://ui/daily_ledger_panel.gd")

var external_ledger_handler: bool = false

var _overlay_parent: Node = null
var _active_ledger: Control = null
var _signals_connected: bool = false


func _ready() -> void:
	custom_minimum_size = Vector2(240.0, 56.0)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_theme_font_size_override("font_size", 21)
	pressed.connect(_on_pressed)
	_connect_manager_signals()
	refresh_display()


func _exit_tree() -> void:
	if _signals_connected and TimeWeatherManager != null:
		if TimeWeatherManager.phase_changed.is_connected(_on_phase_changed):
			TimeWeatherManager.phase_changed.disconnect(_on_phase_changed)
		if TimeWeatherManager.weather_changed.is_connected(_on_weather_changed):
			TimeWeatherManager.weather_changed.disconnect(_on_weather_changed)
		if TimeWeatherManager.day_ended.is_connected(_on_day_ended):
			TimeWeatherManager.day_ended.disconnect(_on_day_ended)
		_signals_connected = false
	if _active_ledger != null and is_instance_valid(_active_ledger):
		if _active_ledger.has_signal("closed") and _active_ledger.is_connected("closed", _on_ledger_closed):
			_active_ledger.disconnect("closed", _on_ledger_closed)
	_active_ledger = null


## 可选：由外部（如 TownWorld）指定弹窗挂载的 OverlayLayer
func set_overlay_parent(parent_node: Node) -> void:
	_overlay_parent = parent_node


## 刷新胶囊文案、悬浮加成提示与随昼夜变化的暖绘本底色
func refresh_display() -> void:
	if TimeWeatherManager == null:
		text = "第1天 · 清晨 · ☀晴"
		return

	var day_num: int = TimeWeatherManager.day_number
	var phase_name: String = TimeWeatherManager.get_phase_display_name()
	var weather_short: String = TimeWeatherManager.get_weather_short_label()
	text = "第%d天 · %s · %s" % [day_num, phase_name, weather_short]
	tooltip_text = "%s\n点击查看经营日报" % TimeWeatherManager.get_active_buff_hint()
	_apply_phase_pill_style(TimeWeatherManager.current_phase_id)


func get_buff_hint_text() -> String:
	if TimeWeatherManager == null:
		return ""
	return TimeWeatherManager.get_active_buff_hint()


## 打开最新日报弹窗（若首日尚未跨天，则自动展示当日实时经营速报）
func open_daily_ledger() -> Control:
	if _active_ledger != null and is_instance_valid(_active_ledger):
		_active_ledger.move_to_front()
		return _active_ledger

	var host: Node = _resolve_overlay_host()
	# 若同层已有其他模态弹窗开启，避免叠层冲突（与主城弹窗互斥保持一致）
	if _overlay_parent != null and is_instance_valid(_overlay_parent) and _overlay_parent.get_child_count() > 0:
		return null

	var panel: Control = LEDGER_PANEL_SCRIPT.new() as Control
	var summary: Dictionary = {}
	if TimeWeatherManager != null:
		if not TimeWeatherManager.last_ledger.is_empty():
			summary = TimeWeatherManager.last_ledger
		else:
			summary = TimeWeatherManager.get_live_ledger_summary()
	panel.call("setup", summary)

	if host != null:
		host.add_child(panel)
	_active_ledger = panel
	if panel.has_signal("closed"):
		panel.connect("closed", _on_ledger_closed)
	ledger_opened.emit(panel)
	return panel


func _on_ledger_closed() -> void:
	_active_ledger = null


func _apply_phase_pill_style(phase_id: String) -> void:
	var bg_normal: Color = Color("#FFF7E2")
	var bg_hover: Color = Color("#FFFBF0")
	var bg_pressed: Color = Color("#EFE0C0")

	match phase_id:
		"morning":
			bg_normal = Color("#FFF9E6")
			bg_hover = Color("#FFFDF2")
			bg_pressed = Color("#EFE2C4")
		"afternoon":
			bg_normal = Color("#FFF2D4")
			bg_hover = Color("#FFF7E4")
			bg_pressed = Color("#EBD5AD")
		"evening":
			bg_normal = Color("#FFE3C4")
			bg_hover = Color("#FFECD6")
			bg_pressed = Color("#EAC59F")
		"night":
			bg_normal = Color("#DCE5F7")
			bg_hover = Color("#E7EEFC")
			bg_pressed = Color("#C4D1EB")

	add_theme_stylebox_override("normal", StorybookUI.make_button_box(bg_normal, StorybookUI.COL_INK, 4, 18, 14.0, 6.0, 2))
	add_theme_stylebox_override("hover", StorybookUI.make_button_box(bg_hover, StorybookUI.COL_INK, 4, 18, 14.0, 6.0, 3))
	add_theme_stylebox_override("pressed", StorybookUI.make_button_box(bg_pressed, StorybookUI.COL_INK, 2, 18, 14.0, 8.0, 1))
	add_theme_stylebox_override("focus", StorybookUI.make_focus_box(18))
	add_theme_color_override("font_color", StorybookUI.COL_INK)
	add_theme_color_override("font_hover_color", StorybookUI.COL_INK)
	add_theme_color_override("font_pressed_color", StorybookUI.COL_INK)
	add_theme_color_override("font_focus_color", StorybookUI.COL_INK)


func _connect_manager_signals() -> void:
	if _signals_connected or TimeWeatherManager == null:
		return
	if not TimeWeatherManager.phase_changed.is_connected(_on_phase_changed):
		TimeWeatherManager.phase_changed.connect(_on_phase_changed)
	if not TimeWeatherManager.weather_changed.is_connected(_on_weather_changed):
		TimeWeatherManager.weather_changed.connect(_on_weather_changed)
	if not TimeWeatherManager.day_ended.is_connected(_on_day_ended):
		TimeWeatherManager.day_ended.connect(_on_day_ended)
	_signals_connected = true


func _resolve_overlay_host() -> Node:
	if _overlay_parent != null and is_instance_valid(_overlay_parent):
		return _overlay_parent
	var tree: SceneTree = get_tree()
	if tree != null:
		if tree.current_scene != null:
			var overlay: Node = tree.current_scene.get_node_or_null("OverlayLayer")
			if overlay != null:
				return overlay
	# 回退：优先挂到祖先 CanvasLayer，再回退到场景树根节点
	var cur: Node = get_parent()
	while cur != null:
		if cur is CanvasLayer:
			return cur
		cur = cur.get_parent()
	if tree != null:
		return tree.root
	return get_parent()


func _on_pressed() -> void:
	if AudioManager != null:
		AudioManager.play_sfx("ui_click")
	badge_clicked.emit()
	if not external_ledger_handler:
		open_daily_ledger()


func _on_phase_changed(_phase_id: String, _display_name: String, _tint: Color) -> void:
	refresh_display()


func _on_weather_changed(_weather_id: String, _display_name: String) -> void:
	refresh_display()


func _on_day_ended(_summary: Dictionary) -> void:
	refresh_display()
