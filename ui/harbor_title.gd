extends Control

const PanelScript := preload("res://ui/pocket_panel.gd")
const WORLD := "res://world/town_world.tscn"
var _slot := 1
var _start: Button
var _choose: Button
var _actions: VBoxContainer
var _header: VBoxContainer
var _cover: TextureRect
var _modal: Control
var _loading := false
var _pending_enter := false
var _app_paused := false
var _window_unfocused := false


func _is_suspended() -> bool:
	return _app_paused or _window_unfocused


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	get_tree().quit_on_go_back = false
	SaveManager.reset_all_state()
	var cfg := ConfigFile.new()
	if cfg.load("user://profile.cfg") == OK:
		_slot = clampi(int(cfg.get_value("game", "slot", 1)), 1, 3)
	SaveManager.select_slot(_slot)
	var sky := ColorRect.new()
	sky.color = Color("#CDF1E6")
	add_child(sky)
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cover = TextureRect.new()
	_cover.texture = preload("res://assets/ui/harbor_cover.png")
	_cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(_cover)
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_header = VBoxContainer.new()
	_header.alignment = BoxContainer.ALIGNMENT_CENTER
	_header.add_theme_constant_override("separation", 0)
	add_child(_header)
	_caption("猫咪生活小镇", 128, Color("#77442C"), 18)
	_caption("C A T   L I F E   T O W N", 38, Color("#255E55"), 8)
	_actions = VBoxContainer.new()
	_actions.add_theme_constant_override("separation", 28)
	add_child(_actions)
	_start = _action(_actions, "进入小镇", _enter, "mint")
	_start.name = "EnterTown"
	_start.custom_minimum_size.y = 155
	_start.add_theme_font_size_override("font_size", 55)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	_actions.add_child(row)
	_choose = _action(row, "我的小镇", _slots)
	_action(row, "设置", _settings)
	_update_caption()
	resized.connect(_layout)
	_layout()
	_header.modulate.a = 0
	_actions.modulate.a = 0
	var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(_header, "modulate:a", 1.0, 0.36)
	tw.tween_property(_actions, "modulate:a", 1.0, 0.22)


func _caption(value: String, px: int, tint: Color, border: int) -> void:
	var label := Label.new()
	label.text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_color_override("font_outline_color", Color("#FFF9E8"))
	label.add_theme_constant_override("outline_size", border)
	label.add_theme_color_override("font_shadow_color", Color("#7F4021", 0.22))
	label.add_theme_constant_override("shadow_offset_y", border / 3)
	_header.add_child(label)


func _action(parent: Control, caption: String, action: Callable, style := "cream") -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 128)
	b.text = caption
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 37)
	StorybookUI.style_cta_button(b, style, 48)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _layout() -> void:
	var insets := SafeAreaHelper.get_viewport_insets(get_viewport())
	var width := minf(770, size.x - 130.0 - insets.left - insets.right)
	var center: float = (size.x + insets.left - insets.right) * 0.5
	_header.size = Vector2(size.x, 260)
	_header.position = Vector2(0.0, maxf(insets.top, size.y * 0.19 - 130.0))
	_actions.size = Vector2(width, 312)
	_actions.position = Vector2(center - width * 0.5, size.y - maxf(insets.bottom + 46.0, size.y * 0.072) - 312.0)


func _update_caption() -> void:
	_start.text = "继续生活" if SaveManager.has_save() else "初到小镇"
	_choose.text = "存档  ·  %d" % _slot


func _open(title: String):
	if is_instance_valid(_modal):
		_modal.queue_free()
	_modal = PanelScript.new(title)
	add_child(_modal)
	return _modal


func _slots() -> void:
	var modal = _open("我的小镇")
	modal.copy("三个小镇各自独立，自动保存在这台设备上。")
	for number in range(1, 4):
		var desc := SaveManager.slot_summary(number)
		var choice := "%d 号小镇   %s" % [number, desc]
		modal.button(choice, _select.bind(number), "mint" if number == _slot else "cream")
	if SaveManager.has_save():
		modal.button("清除 %d 号小镇…" % _slot, _confirm_reset, "cream")


func _select(number: int) -> void:
	_slot = number
	SaveManager.select_slot(_slot)
	var cfg := ConfigFile.new()
	cfg.set_value("game", "slot", _slot)
	cfg.save("user://profile.cfg")
	_update_caption()
	_modal.queue_free()


func _confirm_reset() -> void:
	var modal = _open("清除本地存档")
	modal.copy("将永久删除 %d 号小镇及它的备份。其他小镇、声音与震动设置不受影响。" % _slot)
	modal.copy(SaveManager.slot_summary(_slot), 34, Color("#943624"))
	modal.button("保留，返回存档", _slots)
	modal.button("确认永久删除 %d 号小镇" % _slot, func() -> void:
		if SaveManager.reset_save():
			SaveManager.reset_all_state()
			_update_caption()
			_slots()
		else:
			_open("未能清除").copy(SaveManager.last_error)
	, "coral")


func _settings() -> void:
	var modal = _open("设置")
	modal.add_settings()
	modal.button("制作与授权", _credits, "cream")


func _credits() -> void:
	var modal = _open("制作与授权")
	modal.copy("猫咪生活小镇   ·   Cat Life Town", 40)
	modal.copy("小镇制作  ·  Cat Life Town 项目组\n开发协作  ·  Codex 与 Antigravity\n绘本插画  ·  项目原画与 AI 辅助绘制\n音乐  ·  温泉小街、月亮靠岸、翻面正好", 31)
	modal.copy("文字  ·  霞鹜文楷轻便版\nLXGW 与 The Klee Project Authors", 30)
	modal.button("查看字体许可", _license, "cream")
	modal.copy("进度只保存在本机。清除应用数据或卸载前请注意备份。", 28)


func _license() -> void:
	var modal = _open("字体许可")
	var license_text := FileAccess.get_file_as_string("res://assets/fonts/OFL.txt")
	var label: Label = modal.copy(license_text, 26)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT


func _enter() -> void:
	if _loading or _is_suspended() or is_instance_valid(_modal):
		return
	SaveManager.load_game()
	if SaveManager.write_blocked:
		var modal = _open("存档已保护")
		modal.copy(SaveManager.last_error)
		modal.button("换一个小镇", _slots)
		return
	_loading = true
	_pending_enter = false
	_start.disabled = true
	_start.text = "正沿着海风回家…"
	AudioManager.play_sfx("ui_click")
	await get_tree().process_frame
	if not is_inside_tree():
		return
	if _is_suspended():
		_pending_enter = true
		return
	_complete_enter()


func _complete_enter() -> void:
	if not is_inside_tree():
		return
	if _is_suspended():
		_pending_enter = true
		return
	_pending_enter = false
	var world := load(WORLD) as PackedScene
	var tree := get_tree()
	if not world or tree.change_scene_to_packed(world) != OK:
		_loading = false
		_start.disabled = false
		_update_caption()
		_open("暂时不能进镇").copy("场景没有准备好，请重试。")
		return
	tree.paused = false


func _unhandled_key_input(event: InputEvent) -> void:
	if _app_paused or _window_unfocused:
		return
	if event.is_action_pressed("ui_cancel"):
		_back()


func _cancel_held_buttons() -> void:
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is BaseButton:
			(node as BaseButton).notification(Control.NOTIFICATION_SCROLL_BEGIN)
		for child in node.get_children():
			stack.append(child)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			if is_inside_tree() and not _app_paused and not _window_unfocused:
				_back()
		NOTIFICATION_APPLICATION_PAUSED:
			_app_paused = true
			_cancel_held_buttons()
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_window_unfocused = true
			_cancel_held_buttons()
		NOTIFICATION_APPLICATION_RESUMED:
			_app_paused = false
			if not _is_suspended() and _pending_enter:
				_pending_enter = false
				_complete_enter.call_deferred()
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_window_unfocused = false
			if not _is_suspended() and _pending_enter:
				_pending_enter = false
				_complete_enter.call_deferred()


func _back() -> void:
	if is_instance_valid(_modal):
		_modal.queue_free()
	else:
		var modal = _open("离开小镇？")
		modal.button("继续停留", modal.queue_free)
		modal.button("退出游戏", AudioManager.quit_cleanly, "cream")
